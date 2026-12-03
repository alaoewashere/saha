import Link from 'next/link';
import { isLocale } from '@saha/localization';
import { notFound } from 'next/navigation';
import { createSupabaseServerClient } from '../../../../../lib/supabase/server';

const copy = {
  en: {
    analytics: 'Analytics', activity: 'Activity log', description: 'How SAHA is doing, and what happened.',
    received: 'received this month', bookingsWeek: 'Bookings this week', perDay: 'Bookings per day',
    busiest: 'Busiest fields', emptyFields: 'No bookings in this range.', marketBookings: 'Bookings by market',
    confirmed: 'Confirmed', cancelled: 'Cancelled', bookingValue: 'Confirmed value', week: 'Week', month: 'Month', year: 'Year',
    all: 'All', applications: 'Applications', fields: 'Fields', money: 'Money', support: 'Support', security: 'Security',
    empty: 'No activity is available for this filter.', loadError: 'The report data could not be loaded. Refresh to try again.',
    showMore: 'Show more', reason: 'Reason', today: 'Today', yesterday: 'Yesterday', justNow: 'Just now',
    action: {
      'booking.admin.confirmed': 'Confirmed a booking payment', 'booking.admin.cancelled': 'Cancelled a booking',
      'customer.suspended': 'Suspended a customer account', 'customer.unsuspended': 'Restored a customer account',
      'subscription.trial.extended': 'Gave 7 extra days to a field', 'refund.case.opened': 'Opened a refund case',
      'refund.case.decided': 'Decided a refund case', 'booking.dispute.opened': 'Opened a booking dispute',
      'booking.dispute.resolved': 'Resolved a booking dispute', 'review.hidden': 'Hid a customer review',
      'review.shown': 'Showed a customer review', 'super_admin_access_session': 'Signed in to SAHA',
      'venue_payment_details.read': 'Viewed field payment details', 'city.availability.changed': 'Changed city availability',
      'owner.payment_details.otp_requirement.changed': 'Changed the phone code setting',
      'venue.application_approved': 'Approved a field application', 'venue.application_rejected': 'Rejected a field application',
      'venue.application_changes_requested': 'Asked for changes to a field application',
    },
  },
  tr: {
    analytics: 'Analitik', activity: 'İşlem geçmişi', description: 'SAHA’nın durumu ve gerçekleşenler.',
    received: 'bu ay alınan', bookingsWeek: 'Bu haftaki rezervasyonlar', perDay: 'Günlük rezervasyonlar',
    busiest: 'En yoğun sahalar', emptyFields: 'Bu aralıkta rezervasyon yok.', marketBookings: 'Pazara göre rezervasyonlar',
    confirmed: 'Onaylandı', cancelled: 'İptal edildi', bookingValue: 'Onaylanan tutar', week: 'Hafta', month: 'Ay', year: 'Yıl',
    all: 'Tümü', applications: 'Başvurular', fields: 'Sahalar', money: 'Finans', support: 'Destek', security: 'Güvenlik',
    empty: 'Bu filtre için işlem yok.', loadError: 'Rapor verileri yüklenemedi. Yenilemek için tekrar deneyin.',
    showMore: 'Daha fazlasını göster', reason: 'Neden', today: 'Bugün', yesterday: 'Dün', justNow: 'Şimdi',
    action: {
      'booking.admin.confirmed': 'Rezervasyon ödemesi onaylandı', 'booking.admin.cancelled': 'Rezervasyon iptal edildi',
      'customer.suspended': 'Müşteri hesabı askıya alındı', 'customer.unsuspended': 'Müşteri hesabı yeniden açıldı',
      'subscription.trial.extended': 'Bir sahaya 7 gün eklendi', 'refund.case.opened': 'İade vakası açıldı',
      'refund.case.decided': 'İade vakası karara bağlandı', 'booking.dispute.opened': 'Rezervasyon itirazı açıldı',
      'booking.dispute.resolved': 'Rezervasyon itirazı çözüldü', 'review.hidden': 'Müşteri değerlendirmesi gizlendi',
      'review.shown': 'Müşteri değerlendirmesi gösterildi', 'super_admin_access_session': 'SAHA yönetimine giriş yapıldı',
      'venue_payment_details.read': 'Saha ödeme bilgileri görüntülendi', 'city.availability.changed': 'Şehir durumu değiştirildi',
      'owner.payment_details.otp_requirement.changed': 'Telefon kodu ayarı değiştirildi',
      'venue.application_approved': 'Saha başvurusu onaylandı', 'venue.application_rejected': 'Saha başvurusu reddedildi',
      'venue.application_changes_requested': 'Saha başvurusu için değişiklik istendi',
    },
  },
  ar: {
    analytics: 'التحليلات', activity: 'سجل النشاط', description: 'أداء ساحة وما حدث.',
    received: 'المستلم هذا الشهر', bookingsWeek: 'حجوزات هذا الأسبوع', perDay: 'الحجوزات يوميًا',
    busiest: 'الملاعب الأكثر حجزًا', emptyFields: 'لا توجد حجوزات في هذه الفترة.', marketBookings: 'الحجوزات حسب السوق',
    confirmed: 'مؤكد', cancelled: 'ملغى', bookingValue: 'قيمة الحجوزات المؤكدة', week: 'أسبوع', month: 'شهر', year: 'سنة',
    all: 'الكل', applications: 'الطلبات', fields: 'الملاعب', money: 'المالية', support: 'الدعم', security: 'الأمان',
    empty: 'لا يتوفر نشاط لهذا المرشح.', loadError: 'تعذر تحميل بيانات التقرير. حدّث الصفحة للمحاولة مجددًا.',
    showMore: 'عرض المزيد', reason: 'السبب', today: 'اليوم', yesterday: 'أمس', justNow: 'الآن',
    action: {
      'booking.admin.confirmed': 'تم تأكيد دفعة حجز', 'booking.admin.cancelled': 'تم إلغاء حجز',
      'customer.suspended': 'تم تعليق حساب عميل', 'customer.unsuspended': 'تمت إعادة حساب عميل',
      'subscription.trial.extended': 'أُضيفت 7 أيام إلى ملعب', 'refund.case.opened': 'فُتحت حالة استرداد',
      'refund.case.decided': 'اتُخذ قرار بشأن الاسترداد', 'booking.dispute.opened': 'فُتح نزاع حجز',
      'booking.dispute.resolved': 'حُسم نزاع حجز', 'review.hidden': 'أُخفي تقييم عميل',
      'review.shown': 'أُظهر تقييم عميل', 'super_admin_access_session': 'تم تسجيل الدخول إلى ساحة',
      'venue_payment_details.read': 'عُرضت بيانات الدفع للملعب', 'city.availability.changed': 'تغير توفر المدينة',
      'owner.payment_details.otp_requirement.changed': 'تغير إعداد رمز الهاتف',
      'venue.application_approved': 'تمت الموافقة على طلب ملعب', 'venue.application_rejected': 'رُفض طلب ملعب',
      'venue.application_changes_requested': 'طُلب تعديل طلب ملعب',
    },
  },
} as const;

type Locale = 'en' | 'tr' | 'ar';
type AuditRow = { event_id: number; action: string; entity_type: string; reason: string; created_at: string; category: string };
type SubscriptionStats = { market_id: string; currency_code: 'IQD' | 'TRY'; subscription_count: number | string; active_trial_count: number | string; paid_subscription_count: number | string; active_monthly_value_minor: number | string; received_this_month_minor: number | string };
type BookingMarketStats = { market_id: string; currency_code: 'IQD' | 'TRY'; booking_count: number | string; confirmed_count: number | string; cancelled_count: number | string; confirmed_booking_value_minor: number | string; verified_incoming_minor: number | string };
type BookingRow = { venue_id: string; venue_name: string; slot_start: string; created_at: string };

function money(value: number | string, currency: string, locale: string) {
  const minor = Number(value);
  return new Intl.NumberFormat(locale, { style: 'currency', currency, maximumFractionDigits: currency === 'TRY' ? 2 : 0 }).format(currency === 'TRY' ? minor / 100 : minor);
}

function relativeTime(value: string, locale: Locale, now: Date, t: (typeof copy)[Locale]) {
  const date = new Date(value);
  const seconds = Math.max(0, Math.floor((now.getTime() - date.getTime()) / 1000));
  if (seconds < 60) return t.justNow;
  if (seconds < 3600) return new Intl.RelativeTimeFormat(locale, { numeric: 'auto' }).format(-Math.floor(seconds / 60), 'minute');
  const dayStart = Date.UTC(now.getUTCFullYear(), now.getUTCMonth(), now.getUTCDate());
  const eventDay = Date.UTC(date.getUTCFullYear(), date.getUTCMonth(), date.getUTCDate());
  const dayDifference = Math.floor((dayStart - eventDay) / 86_400_000);
  if (dayDifference === 0) return t.today;
  if (dayDifference === 1) return t.yesterday;
  if (dayDifference > 1 && dayDifference < 7) return new Intl.RelativeTimeFormat(locale, { numeric: 'auto' }).format(-dayDifference, 'day');
  return new Intl.DateTimeFormat(locale, { month: 'short', day: 'numeric', timeZone: 'UTC' }).format(date);
}

function actionLabel(row: AuditRow, locale: Locale) {
  const labels = copy[locale].action as Record<string, string>;
  if (labels[row.action]) return labels[row.action];
  const known = Object.entries(labels).find(([action]) => row.action.startsWith(`${action}.`));
  if (known) return known[1];
  const safeEntity = row.entity_type.replaceAll('_', ' ');
  return locale === 'ar' ? `تم تحديث ${safeEntity}` : locale === 'tr' ? `${safeEntity} güncellendi` : `Updated ${safeEntity}`;
}

export default async function AdminReportsPage({
  params,
  searchParams,
}: {
  params: Promise<{ locale: string }>;
  searchParams: Promise<{ tab?: string; category?: string; range?: string; more?: string }>;
}) {
  const { locale: rawLocale } = await params;
  if (!isLocale(rawLocale)) notFound();
  const locale = rawLocale as Locale;
  const t = copy[locale];
  const query = await searchParams;
  const tab = query.tab === 'activity' ? 'activity' : 'analytics';
  const allowed = ['applications', 'fields', 'money', 'support', 'security'];
  const category = allowed.includes(query.category ?? '') ? query.category! : 'all';
  const range = query.range === 'month' || query.range === 'year' ? query.range : 'week';
  const client = await createSupabaseServerClient();
  const [subscriptionsResult, auditResult, weeklyBookingsResult, bookingMarketsResult] = await Promise.all([
    tab === 'analytics' ? client.from('admin_market_subscription_analytics').select('*').order('market_id') : { data: [], error: null },
    tab === 'activity' ? client.rpc('admin_list_audit_events', { p_limit: 200 }) : { data: [], error: null },
    tab === 'analytics' ? client.rpc('admin_list_bookings', { p_status: null, p_limit: 200 }) : { data: [], error: null },
    tab === 'analytics' ? client.from('admin_market_booking_analytics').select('*').order('market_id') : { data: [], error: null },
  ]);
  const subscriptions = (subscriptionsResult.data ?? []) as SubscriptionStats[];
  const audit = (auditResult.data ?? []) as AuditRow[];
  const bookingRows = (weeklyBookingsResult.data ?? []) as BookingRow[];
  const bookingMarkets = (bookingMarketsResult.data ?? []) as BookingMarketStats[];
  const rows = audit.filter((item) => category === 'all' || item.category === category);
  const failed = Boolean(subscriptionsResult.error || auditResult.error || weeklyBookingsResult.error || bookingMarketsResult.error);
  // This request-time reference is shared by all range calculations in one render.
  const now = new Date();
  const today = new Date(Date.UTC(now.getUTCFullYear(), now.getUTCMonth(), now.getUTCDate()));
  const bucketCount = range === 'week' ? 7 : range === 'month' ? 30 : 12;
  const rangeStart = range === 'year'
    ? new Date(Date.UTC(today.getUTCFullYear(), today.getUTCMonth() - 11, 1))
    : range === 'week'
      ? new Date(today.getTime() - today.getUTCDay() * 86_400_000)
      : new Date(today.getTime() - (bucketCount - 1) * 86_400_000);
  const rangedBookings = bookingRows.filter((row) => {
    const created = new Date(row.created_at).getTime();
    return created >= rangeStart.getTime() && created <= now.getTime();
  });
  const weeklyStart = today.getTime() - today.getUTCDay() * 86_400_000;
  const bookingsThisWeek = bookingRows.filter((row) => new Date(row.created_at).getTime() >= weeklyStart && new Date(row.created_at).getTime() <= now.getTime()).length;
  const labels = Array.from({ length: bucketCount }, (_, index) => {
    const date = range === 'year'
      ? new Date(Date.UTC(rangeStart.getUTCFullYear(), rangeStart.getUTCMonth() + index, 1))
      : new Date(rangeStart.getTime() + index * 86_400_000);
    return new Intl.DateTimeFormat(locale, range === 'year' ? { month: 'short', timeZone: 'UTC' } : range === 'week' ? { weekday: 'short', timeZone: 'UTC' } : { day: 'numeric', timeZone: 'UTC' }).format(date);
  });
  const chartCounts = Array.from({ length: bucketCount }, () => 0);
  for (const booking of rangedBookings) {
    const created = new Date(booking.created_at);
    const index = range === 'year'
      ? (created.getUTCFullYear() - rangeStart.getUTCFullYear()) * 12 + created.getUTCMonth() - rangeStart.getUTCMonth()
      : Math.floor((Date.UTC(created.getUTCFullYear(), created.getUTCMonth(), created.getUTCDate()) - rangeStart.getTime()) / 86_400_000);
    if (index >= 0 && index < chartCounts.length) chartCounts[index] += 1;
  }
  const maxCount = Math.max(1, ...chartCounts);
  const busiestFields = [...rangedBookings.reduce((map, booking) => {
    const field = map.get(booking.venue_id) ?? { name: booking.venue_name, count: 0 };
    field.count += 1;
    map.set(booking.venue_id, field);
    return map;
  }, new Map<string, { name: string; count: number }>()).entries()]
    .map(([venueId, field]) => ({ venueId, ...field }))
    .sort((a, b) => b.count - a.count)
    .slice(0, 5);
  const marketSummaries = (['IQ', 'TR'] as const).map((marketId) => ({
    marketId,
    currencyCode: (marketId === 'IQ' ? 'IQD' : 'TRY') as 'IQD' | 'TRY',
    row: subscriptions.find((item) => item.market_id === marketId && item.currency_code === (marketId === 'IQ' ? 'IQD' : 'TRY')),
  }));
  const tabs = [['analytics', t.analytics], ['activity', t.activity]] as const;
  const categories = [['all', t.all], ['applications', t.applications], ['fields', t.fields], ['money', t.money], ['support', t.support], ['security', t.security]] as const;
  const visibleRows = query.more === '1' ? rows : rows.slice(0, 30);
  const ranges = [['week', t.week], ['month', t.month], ['year', t.year]] as const;
  const categoryLabel: Record<string, string> = {
    applications: t.applications, fields: t.fields, money: t.money, support: t.support, security: t.security,
  };

  return <main className="shell admin-reports-page" dir={locale === 'ar' ? 'rtl' : 'ltr'}>
    <div className="admin-workspace-tabs" role="tablist" aria-label={t.description}>
      {tabs.map(([key, label]) => <Link key={key} href={`/${locale}/admin/reports?tab=${key}`} className={tab === key ? 'is-active' : ''} role="tab" aria-selected={tab === key}>{label}</Link>)}
    </div>
    {failed && <p className="admin-state-panel" role="status">{t.loadError}</p>}
    {tab === 'analytics' ? <>
      <div className="admin-report-metrics">
        {marketSummaries.map(({ marketId, currencyCode, row }) => <section className="admin-report-metric" key={`received:${marketId}:${currencyCode}`}><h2>{marketId === 'TR' ? 'Türkiye' : 'Iraq'} · {t.received}</h2><strong>{subscriptionsResult.error ? '—' : money(row?.received_this_month_minor ?? 0, currencyCode, locale)}</strong></section>)}
        <section className="admin-report-metric"><h2>{t.bookingsWeek}</h2><strong>{weeklyBookingsResult.error ? '—' : bookingsThisWeek}</strong></section>
      </div>
      <div className="admin-workspace-tabs admin-report-ranges" aria-label={t.perDay}>
        {ranges.map(([key, label]) => <Link key={key} href={`/${locale}/admin/reports?tab=analytics&range=${key}`} className={range === key ? 'is-active' : ''} aria-current={range === key ? 'page' : undefined}>{label}</Link>)}
      </div>
      <section className="admin-report-chart">
        <h2>{t.perDay}</h2>
        <div className={`admin-report-bars is-${range}`} role="img" aria-label={labels.map((label, index) => `${label}: ${chartCounts[index]}`).join(', ')}>
          {labels.map((label, index) => <div className="admin-report-bar-column" key={`${label}:${index}`}><span className="admin-report-bar" style={{ height: `${Math.max(chartCounts[index] ? 6 : 0, (chartCounts[index] / maxCount) * 100)}%` }} title={`${label}: ${chartCounts[index]}`} />{(range !== 'month' || index % 5 === 0 || index === labels.length - 1) && <small>{label}</small>}</div>)}
        </div>
      </section>
      <section className="admin-workspace-card admin-busiest-fields">
        <h2>{t.busiest}</h2>
        {weeklyBookingsResult.error ? <p>{t.loadError}</p> : busiestFields.length === 0 ? <p>{t.emptyFields}</p> : <div className="admin-data-list">{busiestFields.map((field) => <article className="admin-data-row" key={field.venueId}><strong>{field.name}</strong><span>{field.count}</span></article>)}</div>}
      </section>
      <section className="admin-workspace-card admin-busiest-fields admin-market-bookings">
        <h2>{t.marketBookings}</h2>
        {bookingMarketsResult.error ? <p>{t.loadError}</p> : bookingMarkets.length === 0 ? <p>{t.emptyFields}</p> : <div className="admin-data-list">{bookingMarkets.map((market) => <article className="admin-data-row" key={`${market.market_id}:${market.currency_code}`}>
          <strong>{market.market_id === 'TR' ? 'Türkiye' : market.market_id === 'IQ' ? 'Iraq' : market.market_id} · {market.currency_code}</strong>
          <span>{t.confirmed}: {market.confirmed_count} · {t.cancelled}: {market.cancelled_count} · {t.bookingValue}: {money(market.confirmed_booking_value_minor, market.currency_code, locale)}</span>
        </article>)}</div>}
      </section>
    </> : <>
      <div className="admin-workspace-tabs" aria-label={t.security}>
        {categories.map(([key, label]) => <Link key={key} href={`/${locale}/admin/reports?tab=activity${key === 'all' ? '' : `&category=${key}`}`} className={category === key ? 'is-active' : ''}>{label}</Link>)}
      </div>
      {auditResult.error ? <p className="admin-state-panel" role="status">{t.loadError}</p> : rows.length === 0 ? <p className="admin-state-panel">{t.empty}</p> : <div className="admin-data-list">{visibleRows.map((row) => <details className="admin-reference-record" key={row.event_id}>
        <summary className="admin-reference-summary">
          <div><time dateTime={row.created_at}>{relativeTime(row.created_at, locale, now, t)}</time></div>
          <div><p>{actionLabel(row, locale)}</p></div>
          <div><span>{categoryLabel[row.category] ?? row.category}</span></div>
        </summary>
        <div className="admin-reference-detail">{row.reason && <p>{t.reason}: {row.reason}</p>}</div>
      </details>)}</div>}
      {rows.length > 30 && query.more !== '1' && <Link className="admin-inline-link" href={`/${locale}/admin/reports?tab=activity${category === 'all' ? '' : `&category=${category}`}&more=1`}>{t.showMore}</Link>}
    </>}
  </main>;
}
