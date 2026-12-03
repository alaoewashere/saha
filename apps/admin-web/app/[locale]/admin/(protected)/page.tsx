import { isLocale, type Locale } from '@saha/localization';
import { notFound } from 'next/navigation';
import Link from 'next/link';
import { createSupabaseServerClient } from '../../../../lib/supabase/server';

type VenueRow = {
  id: string;
  city_id: string;
  display_name: string;
  currency_code: string;
  hourly_price_minor: number | string;
  publication_status: string;
};

const copy = {
  en: {
    waiting: (n: number) => `${n} application${n === 1 ? '' : 's'} waiting for your review`,
    reviewed: 'Everything is reviewed',
    reviewHelp: 'Check the details, then approve, ask for changes, or reject.',
    reviewedHelp: 'Nothing is waiting for you right now.',
    reviewNow: 'Review now',
    liveFields: 'Fields live in the app',
    owners: 'Owners',
    citiesOpen: 'Cities open',
    alsoWaiting: 'Also waiting',
    payments: 'Subscription payments to check',
    refunds: 'Open refund cases',
    nothingWaiting: 'Nothing else is waiting.',
    latestFields: 'Latest fields',
    noFields: 'No fields yet.',
    loadError: 'We could not load this. Try again.',
    queuesUnavailable: 'Payment and refund counts are temporarily unavailable. Other dashboard information is still shown.',
    retry: 'Try again',
    status: { draft: 'Draft', published: 'Published', pending_review: 'In review', suspended: 'Suspended', archived: 'Archived' },
  },
  tr: {
    waiting: (n: number) => `${n} başvuru incelemenizi bekliyor`,
    reviewed: 'Tüm başvurular incelendi',
    reviewHelp: 'Ayrıntıları kontrol edin; onaylayın, değişiklik isteyin veya reddedin.',
    reviewedHelp: 'Şu anda incelemenizi bekleyen başvuru yok.',
    reviewNow: 'Şimdi incele',
    liveFields: 'Uygulamadaki sahalar',
    owners: 'İşletmeciler',
    citiesOpen: 'Açık şehirler',
    alsoWaiting: 'Diğer bekleyenler',
    payments: 'Kontrol edilecek abonelik ödemeleri',
    refunds: 'Açık iade dosyaları',
    nothingWaiting: 'Bekleyen başka işlem yok.',
    latestFields: 'Son sahalar',
    noFields: 'Henüz saha yok.',
    loadError: 'Bu yüklenemedi. Tekrar deneyin.',
    queuesUnavailable: 'Ödeme ve iade sayıları geçici olarak kullanılamıyor. Diğer panel bilgileri gösteriliyor.',
    retry: 'Tekrar dene',
    status: { draft: 'Taslak', published: 'Yayımlandı', pending_review: 'İncelemede', suspended: 'Askıya alındı', archived: 'Arşivlendi' },
  },
  ar: {
    waiting: (n: number) => `${n} طلبات بانتظار مراجعتك`,
    reviewed: 'تمت مراجعة جميع الطلبات',
    reviewHelp: 'راجع التفاصيل، ثم وافق أو اطلب التعديلات أو ارفض.',
    reviewedHelp: 'لا توجد طلبات تنتظر مراجعتك الآن.',
    reviewNow: 'راجع الآن',
    liveFields: 'الملاعب المتاحة في التطبيق',
    owners: 'المالكون',
    citiesOpen: 'المدن المفتوحة',
    alsoWaiting: 'ما ينتظر أيضاً',
    payments: 'مدفوعات اشتراك تحتاج إلى تحقق',
    refunds: 'حالات استرداد مفتوحة',
    nothingWaiting: 'لا يوجد شيء آخر ينتظر.',
    latestFields: 'أحدث الملاعب',
    noFields: 'لا توجد ملاعب بعد.',
    loadError: 'تعذر تحميل البيانات. حاول مرة أخرى.',
    queuesUnavailable: 'أعداد المدفوعات والاستردادات غير متاحة مؤقتًا. ستظل بقية معلومات لوحة التحكم ظاهرة.',
    retry: 'حاول مرة أخرى',
    status: { draft: 'مسودة', published: 'منشور', pending_review: 'قيد المراجعة', suspended: 'موقوف', archived: 'مؤرشف' },
  },
} as const;

function priceLabel(value: number | string, currency: string, locale: Locale) {
  const amount = Number(value) / (currency === 'TRY' ? 100 : 1);
  return new Intl.NumberFormat(locale, {
    style: 'currency',
    currency,
    minimumFractionDigits: currency === 'TRY' ? 2 : 0,
    maximumFractionDigits: currency === 'TRY' ? 2 : 0,
  }).format(amount);
}

export default async function AdminHome({ params }: { params: Promise<{ locale: string }> }) {
  const { locale: rawLocale } = await params;
  if (!isLocale(rawLocale)) notFound();
  const locale = rawLocale as Locale;
  const t = copy[locale];
  const supabase = await createSupabaseServerClient();
  const [waiting, totalFields, liveFields, cities, memberships, latest, paymentProofs, refunds] = await Promise.all([
    supabase.from('venue_applications').select('id', { count: 'exact', head: true }).eq('status', 'submitted'),
    supabase.from('venues').select('id', { count: 'exact', head: true }).neq('publication_status', 'archived'),
    supabase.from('venues').select('id', { count: 'exact', head: true }).eq('publication_status', 'published'),
    supabase.from('cities').select('id', { count: 'exact', head: true }).eq('is_enabled', true),
    supabase.from('venue_memberships').select('user_id').is('revoked_at', null).is('active_until', null),
    supabase.from('venues').select('id,city_id,display_name,currency_code,hourly_price_minor,publication_status').neq('publication_status', 'archived').order('created_at', { ascending: false }).limit(8),
    supabase.rpc('admin_list_subscription_payment_proofs'),
    supabase.rpc('admin_list_refund_cases'),
  ]);
  const failedCoreQueries = ([
    ['submitted_applications', waiting],
    ['field_count', totalFields],
    ['published_field_count', liveFields],
    ['enabled_cities', cities],
    ['active_owner_memberships', memberships],
    ['latest_fields', latest],
  ] as const).flatMap(([name, result]) => result.error ? [name] : []);
  if (failedCoreQueries.length > 0) {
    console.error('[admin-home] required_queries_failed', { queries: failedCoreQueries });
    return <main className="admin-home-reference" dir={locale === 'ar' ? 'rtl' : 'ltr'}><p role="alert">{t.loadError}</p><Link href={`/${locale}/admin`}>{t.retry}</Link></main>;
  }
  const unavailableQueues = [
    ...(paymentProofs.error ? ['subscription_payment_proofs'] : []),
    ...(refunds.error ? ['refund_cases'] : []),
  ];
  if (unavailableQueues.length > 0) {
    console.error('[admin-home] review_queues_unavailable', { queues: unavailableQueues });
  }
  const fields = (latest.data ?? []) as VenueRow[];
  const cityIds = [...new Set(fields.map((field) => field.city_id))];
  const cityResult = cityIds.length
    ? await supabase.from('cities').select('id,name_en,name_ar,name_tr').in('id', cityIds)
    : { data: [], error: null };
  const cityById = new Map((cityResult.data ?? []).map((city) => [city.id, city]));
  const fieldCount = totalFields.count ?? 0;
  const publishedCount = liveFields.count ?? 0;
  const waitingCount = waiting.count ?? 0;
  const ownerCount = new Set((memberships.data ?? []).map((membership) => membership.user_id)).size;
  const paymentCount = paymentProofs.error ? null : (paymentProofs.data ?? []).filter((proof: { status?: string }) => proof.status === 'pending').length;
  const refundCount = refunds.error ? null : (refunds.data ?? []).filter((item: { status?: string }) => item.status === 'open').length;
  const progress = fieldCount ? Math.min(100, Math.round(publishedCount / fieldCount * 100)) : 0;
  return (
    <main className="admin-home-reference" dir={locale === 'ar' ? 'rtl' : 'ltr'}>
      <section className="admin-home-hero">
        <div>
          <h2>{waitingCount ? t.waiting(waitingCount) : t.reviewed}</h2>
          <p>{waitingCount ? t.reviewHelp : t.reviewedHelp}</p>
        </div>
        {waitingCount > 0 && <Link className="admin-home-hero-button" href={`/${locale}/admin/applications?status=submitted`}>{t.reviewNow}</Link>}
      </section>
      <section className="admin-home-metrics" aria-label={t.liveFields}>
        <div className="admin-home-metric">
          <h3>{t.liveFields}</h3>
          <strong><bdi>{publishedCount} of {fieldCount}</bdi></strong>
          <div className="admin-home-progress" role="progressbar" aria-label={t.liveFields} aria-valuemin={0} aria-valuemax={fieldCount || 1} aria-valuenow={publishedCount}><i style={{ width: `${progress}%` }} /></div>
        </div>
        <div className="admin-home-metric"><h3>{t.owners}</h3><strong>{ownerCount}</strong></div>
        <div className="admin-home-metric"><h3>{t.citiesOpen}</h3><strong>{cities.count ?? 0}</strong></div>
      </section>
      <section className="admin-home-list" aria-labelledby="admin-also-waiting">
        <h2 id="admin-also-waiting">{t.alsoWaiting}</h2>
        {unavailableQueues.length > 0 && <p className="admin-home-unavailable" role="status">{t.queuesUnavailable}</p>}
        {paymentCount !== null && paymentCount > 0 && <Link className="admin-home-row" href={`/${locale}/admin/money?tab=payments`}><b>{paymentCount}</b><span>{t.payments}</span><span className="admin-home-chevron" aria-hidden="true">›</span></Link>}
        {refundCount !== null && refundCount > 0 && <Link className="admin-home-row" href={`/${locale}/admin/support?tab=refunds`}><b>{refundCount}</b><span>{t.refunds}</span><span className="admin-home-chevron" aria-hidden="true">›</span></Link>}
        {unavailableQueues.length === 0 && paymentCount === 0 && refundCount === 0 && <p className="admin-home-empty">{t.nothingWaiting}</p>}
      </section>
      <section className="admin-home-list" aria-labelledby="admin-latest-fields">
        <h2 id="admin-latest-fields">{t.latestFields}</h2>
        {fields.map((field) => {
          const city = cityById.get(field.city_id);
          const cityName = city ? locale === 'ar' ? city.name_ar : locale === 'tr' ? city.name_tr : city.name_en : '—';
          const state = t.status[field.publication_status as keyof typeof t.status] ?? field.publication_status;
          return <Link key={field.id} className="admin-home-row admin-home-field" href={`/${locale}/admin/venues/${field.id}`}>
            <b>{field.display_name}</b>
            <span>{cityName} · {priceLabel(field.hourly_price_minor, field.currency_code, locale)}</span>
            <strong className={`admin-home-state is-${field.publication_status}`}>{state}</strong>
          </Link>;
        })}
        {fields.length === 0 && <p className="admin-home-empty">{t.noFields}</p>}
      </section>
    </main>
  );
}
