import { isLocale } from '@saha/localization';
import { notFound } from 'next/navigation';
import { createSupabaseServerClient } from '../../../../../lib/supabase/server';
import MarketsCitiesWorkspace, {
  type AdminCityRecord,
  type AdminMarketRecord,
} from '../../../../../components/admin-markets-cities-workspace';
import { AdminSettingsTabs } from '../../../../../components/admin-settings-tabs';

type MarketRow = {
  id: string;
  name_en: string;
  name_ar: string;
  name_tr: string;
  currency_code: string;
  timezone_name: string;
  is_enabled: boolean;
};
type CityRow = {
  id: string;
  market_id: string;
  name_en: string;
  name_ar: string;
  name_tr: string;
  is_enabled: boolean;
};

export default async function MarketsCitiesPage({
  params,
  searchParams,
}: {
  params: Promise<{ locale: string }>;
  searchParams: Promise<{ result?: string }>;
}) {
  const { locale: rawLocale } = await params;
  if (!isLocale(rawLocale)) notFound();
  const locale = rawLocale as 'en' | 'tr' | 'ar';
  const { result } = await searchParams;
  const supabase = await createSupabaseServerClient();
  const [
    marketsResult,
    citiesResult,
    venueCounts,
    publishedCounts,
    pendingCounts,
  ] = await Promise.all([
    supabase
      .from('markets')
      .select(
        'id,name_en,name_ar,name_tr,currency_code,timezone_name,is_enabled',
      )
      .order('id'),
    supabase
      .from('cities')
      .select('id,market_id,name_en,name_ar,name_tr,is_enabled')
      .order('market_id')
      .order('name_en'),
    supabase.from('venues').select('id', { count: 'exact', head: true }),
    supabase
      .from('venues')
      .select('id', { count: 'exact', head: true })
      .eq('publication_status', 'published'),
    supabase
      .from('venue_applications')
      .select('id', { count: 'exact', head: true })
      .in('status', ['submitted', 'changes_requested']),
  ]);

  const markets = (marketsResult.data ?? []) as MarketRow[];
  const cities = (citiesResult.data ?? []) as CityRow[];
  const perCity = await Promise.all(
    cities.map(async (city) => {
      const [venues, applications] = await Promise.all([
        supabase
          .from('venues')
          .select('id', { count: 'exact', head: true })
          .eq('city_id', city.id),
        supabase
          .from('venue_applications')
          .select('id', { count: 'exact', head: true })
          .eq('city_id', city.id),
      ]);
      return [
        city.id,
        venues.count ?? null,
        applications.count ?? null,
        Boolean(venues.error || applications.error),
      ] as const;
    }),
  );
  const counts = new Map(
    perCity.map(([id, venues, applications]) => [id, { venues, applications }]),
  );
  const records: AdminMarketRecord[] = markets.map((market) => ({
    id: market.id,
    name:
      locale === 'ar'
        ? market.name_ar
        : locale === 'tr'
          ? market.name_tr
          : market.name_en,
    currencyCode: market.currency_code,
    timezoneName: market.timezone_name,
    enabled: market.is_enabled,
    cities: cities
      .filter((city) => city.market_id === market.id)
      .map((city): AdminCityRecord => ({
        id: city.id,
        marketId: city.market_id,
        name:
          locale === 'ar'
            ? city.name_ar
            : locale === 'tr'
              ? city.name_tr
              : city.name_en,
        enabled: city.is_enabled,
        venueCount: counts.get(city.id)?.venues ?? null,
        applicationCount: counts.get(city.id)?.applications ?? null,
      })),
  }));
  const failed = Boolean(
    marketsResult.error ||
    citiesResult.error ||
    venueCounts.error ||
    publishedCounts.error ||
    pendingCounts.error ||
    perCity.some(([, , , countError]) => countError) ||
    perCity.length !== cities.length,
  );

  return (
    <>
    <AdminSettingsTabs locale={locale} active="cities" />
    <MarketsCitiesWorkspace
      locale={locale}
      markets={records}
      failed={failed}
      result={result}
      cityChangesAvailable={process.env.SAHA_CITY_ADMIN_ENABLED === 'true'}
      metrics={{
        markets: marketsResult.error ? null : markets.length,
        enabledCities: citiesResult.error
          ? null
          : cities.filter((city) => city.is_enabled).length,
        venues: venueCounts.error ? null : (venueCounts.count ?? 0),
        publishedVenues: publishedCounts.error
          ? null
          : (publishedCounts.count ?? 0),
        pendingApplications: pendingCounts.error
          ? null
          : (pendingCounts.count ?? 0),
      }}
    />
    </>
  );
}
