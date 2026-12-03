import { isLocale } from '@saha/localization';
import { notFound, redirect } from 'next/navigation';
import Link from 'next/link';
import { createSupabaseServerClient } from '../../../lib/supabase/server';
import { SessionHeartbeat } from '../../../components/session-heartbeat';
import { dashboardCopy } from './copy';
import { homeCopy } from './home-copy';
import { HomeCount } from './home-count';
import { describeBackendErrors } from '../../../lib/backend-error';

const copy = dashboardCopy;
type Locale = keyof typeof copy;
type Venue = {
  id: string;
  display_name: string;
  market_id: string;
  publication_status: string;
  archived_at: string | null;
  currency_code: string;
  hourly_price_minor: number;
};
type Booking = {
  id: string;
  venue_id: string;
  slot_start: string;
  status: string;
  currency_code: string;
  customer_label: string | null;
};
type PaymentEvent = {
  amount_minor: number | null;
  created_at: string;
  bookings:
    | { venue_id: string; currency_code: string }
    | { venue_id: string; currency_code: string }[]
    | null;
};
type OpeningHours = { venue_id: string; weekday: number; opens_at: string | null; closes_at: string | null };

async function collectPages<T>(
  first: T[] | null,
  loadPage: (
    from: number,
    to: number,
  ) => PromiseLike<{ data: T[] | null; error: unknown }>,
) {
  const rows = [...(first ?? [])];
  for (let from = rows.length; rows.length >= 1000; from = rows.length) {
    const result = await loadPage(from, from + 999);
    if (result.error) return { rows, failed: true };
    rows.push(...(result.data ?? []));
    if ((result.data ?? []).length < 1000) break;
  }
  return { rows, failed: false };
}

function localDate(instant: Date, timeZone: string) {
  const parts = new Intl.DateTimeFormat('en-CA', {
    timeZone,
    year: 'numeric',
    month: '2-digit',
    day: '2-digit',
  }).formatToParts(instant);
  const value = Object.fromEntries(
    parts.map((part) => [part.type, part.value]),
  );
  return `${value.year}-${value.month}-${value.day}`;
}

function formatMoney(value: number, currency: string, locale: Locale) {
  const amount = currency === 'TRY' ? value / 100 : value;
  return new Intl.NumberFormat(locale, {
    style: 'currency',
    currency,
    maximumFractionDigits: currency === 'TRY' ? 2 : 0,
  }).format(amount);
}

function formatHour(value: string, locale: Locale) {
  return new Intl.DateTimeFormat(locale === 'en' ? 'en-US' : locale, {
    hour: 'numeric', minute: value.slice(3, 5) === '00' ? undefined : '2-digit',
    timeZone: 'UTC',
  }).format(new Date(`2000-01-01T${value.slice(0, 8)}Z`));
}

export default async function OwnerDashboard({
  params,
}: {
  params: Promise<{ locale: string }>;
}) {
  const { locale: rawLocale } = await params;
  if (!isLocale(rawLocale)) notFound();
  const locale = rawLocale as Locale;
  const t = copy[locale];
  const supabase = await createSupabaseServerClient();
  const {
    data: { user },
  } = await supabase.auth.getUser();
  if (!user) redirect(`/${locale}/login`);
  const { data: sessionActive } = await supabase.rpc('touch_current_session');
  if (sessionActive !== true) redirect(`/${locale}/login`);

  const [
    { data: memberships, error: membershipError },
    { data: profile, error: profileError },
  ] = await Promise.all([
    supabase
      .from('venue_memberships')
      .select(
        'venue_id,venues!inner(id,display_name,market_id,publication_status,archived_at,currency_code,hourly_price_minor)',
      )
      .eq('user_id', user.id)
      .is('revoked_at', null),
    supabase
      .from('profiles')
      .select('display_name')
      .eq('user_id', user.id)
      .maybeSingle(),
  ]);
  const venues: Venue[] = (memberships ?? []).flatMap((membership) => {
    const linked = Array.isArray(membership.venues)
      ? membership.venues[0]
      : membership.venues;
    return linked
      ? [
          {
            id: membership.venue_id,
            display_name: linked.display_name,
            market_id: linked.market_id,
            publication_status: linked.publication_status,
            archived_at: linked.archived_at,
            currency_code: linked.currency_code,
            hourly_price_minor: linked.hourly_price_minor,
          },
        ]
      : [];
  });
  if (!membershipError && venues.length === 0)
    redirect(`/${locale}/onboarding`);
  const venueIds = venues.map((venue) => venue.id);
  const now = new Date();
  const weekAhead = new Date(now.getTime() + 7 * 24 * 60 * 60 * 1000);
  const fromDate = new Date(now.getTime() - 90 * 24 * 60 * 60 * 1000);
  const [bookingResult, receiptResult, paymentResult, hoursResult] = venueIds.length
    ? await Promise.all([
        supabase
          .from('bookings')
          .select('id,venue_id,slot_start,status,currency_code,customer_label')
          .in('venue_id', venueIds)
          .gte(
            'slot_start',
            new Date(now.getTime() - 36 * 60 * 60 * 1000).toISOString(),
          )
          .lt('slot_start', weekAhead.toISOString())
          .order('slot_start')
          .range(0, 999),
        supabase
          .from('booking_receipts')
          .select(
            'id,submitted_at,booking_id,bookings!inner(id,venue_id,slot_start,currency_code,amount_due_minor,payment_choice,customer_label)',
            { count: 'exact' },
          )
          .eq('review_status', 'pending')
          .in('bookings.venue_id', venueIds)
          .order('submitted_at', { ascending: false })
          .limit(5),
        supabase
          .from('booking_payment_events')
          .select(
            'amount_minor,created_at,bookings!inner(venue_id,currency_code)',
          )
          .eq('event_type', 'funds_verified')
          .in('bookings.venue_id', venueIds)
          .gte('created_at', fromDate.toISOString())
          .order('created_at')
          .range(0, 999),
        supabase.from('venue_weekly_hours').select('venue_id,weekday,opens_at,closes_at').in('venue_id', venueIds),
      ])
    : [
        { data: [], error: null },
        { data: [], count: 0, error: null },
        { data: [], error: null },
        { data: [], error: null },
      ];
  const [bookingPages, paymentPages] = await Promise.all([
    collectPages<Booking>(bookingResult.data, (from, to) =>
      supabase
        .from('bookings')
        .select('id,venue_id,slot_start,status,currency_code,customer_label')
        .in('venue_id', venueIds)
        .gte(
          'slot_start',
          new Date(now.getTime() - 36 * 60 * 60 * 1000).toISOString(),
        )
        .lt('slot_start', weekAhead.toISOString())
        .order('slot_start')
        .range(from, to),
    ),
    collectPages<PaymentEvent>(paymentResult.data, (from, to) =>
      supabase
        .from('booking_payment_events')
        .select(
          'amount_minor,created_at,bookings!inner(venue_id,currency_code)',
        )
        .eq('event_type', 'funds_verified')
        .in('bookings.venue_id', venueIds)
        .gte('created_at', fromDate.toISOString())
        .order('created_at')
        .range(from, to),
    ),
  ]);
  const dataUnavailable = Boolean(
    membershipError ||
    profileError ||
    bookingResult.error ||
    receiptResult.error ||
    paymentResult.error ||
    bookingPages.failed ||
    paymentPages.failed,
  );
  const operationalIssue = describeBackendErrors([
    membershipError,
    profileError,
    bookingResult.error,
    receiptResult.error,
    paymentResult.error,
    bookingPages.failed ? { message: 'Booking data pagination failed' } : null,
    paymentPages.failed ? { message: 'Payment data pagination failed' } : null,
  ]);
  if (operationalIssue) {
    console.warn('Owner dashboard data unavailable', {
      kind: operationalIssue,
    });
  }
  const bookings = dataUnavailable ? [] : bookingPages.rows;
  const receiptCount = dataUnavailable ? null : (receiptResult.count ?? 0);
  const paymentEvents = dataUnavailable ? [] : paymentPages.rows;
  const timezoneFor = (venueId: string) =>
    venues.find((venue) => venue.id === venueId)?.market_id === 'IQ'
      ? 'Asia/Baghdad'
      : 'Europe/Istanbul';
  const upcomingCount = bookings.filter(
    (booking) =>
      new Date(booking.slot_start) >= now &&
      !['cancelled', 'expired'].includes(booking.status),
  ).length;
  const monthByVenue = new Map(
    venues.map((venue) => [
      venue.id,
      localDate(now, timezoneFor(venue.id)).slice(0, 7),
    ]),
  );
  const totals = new Map<string, number>();
  for (const event of paymentEvents) {
    const booking = Array.isArray(event.bookings)
      ? event.bookings[0]
      : event.bookings;
    if (
      !booking ||
      event.amount_minor === null ||
      !venueIds.includes(booking.venue_id)
    )
      continue;
    const timestamp = new Date(event.created_at);
    const date = localDate(timestamp, timezoneFor(booking.venue_id));
    if (date.slice(0, 7) === monthByVenue.get(booking.venue_id))
      totals.set(
        booking.currency_code,
        (totals.get(booking.currency_code) ?? 0) + event.amount_minor,
      );

  }
  const chartCurrencies = Array.from(
    new Set(venues.map((venue) => (venue.market_id === 'IQ' ? 'IQD' : 'TRY'))),
  );
  const totalsByCurrency = Object.fromEntries(
    chartCurrencies.map((currency) => [currency, totals.get(currency) ?? 0]),
  );
  const firstVenue = venues[0];
  const dateLocale = locale === 'ar' ? 'ar-IQ-u-nu-latn' : locale === 'tr' ? 'tr-TR' : 'en-GB';
  const dateZone = firstVenue ? timezoneFor(firstVenue.id) : 'UTC';
  const datePart = (part: 'weekday' | 'day' | 'month') => new Intl.DateTimeFormat(dateLocale, {
    [part]: part === 'day' ? 'numeric' : 'long', timeZone: dateZone,
  }).format(now);
  const todayLabel = `${datePart('weekday')}, ${datePart('day')} ${datePart('month')}`;

  const h = homeCopy[locale];
  const localHour = Number(new Intl.DateTimeFormat('en-GB', {
    hour: '2-digit', hourCycle: 'h23',
    timeZone: firstVenue ? timezoneFor(firstVenue.id) : 'UTC',
  }).format(now));
  const period = localHour < 12 ? 'morning' : localHour < 17 ? 'afternoon' : 'evening';
  const greeting = h[period];
  const givenName = profile?.display_name?.trim().split(/\s+/)[0];
  const todayBookings = bookings.filter((booking) =>
    !['cancelled', 'expired'].includes(booking.status) &&
    localDate(new Date(booking.slot_start), timezoneFor(booking.venue_id)) ===
      localDate(now, timezoneFor(booking.venue_id)),
  );
  const receivedAmounts = chartCurrencies
    .filter((currency) => (totalsByCurrency[currency] ?? 0) > 0)
    .map((currency) => formatMoney(totalsByCurrency[currency], currency, locale));

  return (
    <main className="owner-new-home owner-new-page-enter">
      <SessionHeartbeat />
      <header className="owner-new-home-header">
        <h1>{greeting}{givenName ? `, ${locale === 'ar' && givenName === 'Omar' ? 'عمر' : givenName}` : ''}</h1>
        <p>{todayLabel}</p>
      </header>
      <section className="owner-new-hero" aria-live="polite">
        <div>
          <h2>{dataUnavailable ? t.bookingDataUnavailableTitle : receiptCount ? h.attention(receiptCount) : h.allCurrent}</h2>
          <p>{dataUnavailable ? t.operationalDataUnavailable : receiptCount ? h.checkBank : h.nothingWaiting[period]}</p>
        </div>
        {receiptCount ? <Link href={`/${locale}/dashboard/payments`}>{h.checkPayments}</Link> : null}
      </section>
      <div className="owner-new-stats">
        <section className="owner-new-stat" aria-labelledby="owner-home-received">
          <h2 id="owner-home-received">{h.received}</h2>
          <strong>{dataUnavailable ? '—' : chartCurrencies.length === 1 ? <HomeCount value={totalsByCurrency[chartCurrencies[0]] ?? 0} prefix={`${chartCurrencies[0]} `} locale={locale} /> : receivedAmounts.length ? receivedAmounts.join(' · ') : '—'}</strong>
        </section>
        <section className="owner-new-stat" aria-labelledby="owner-home-games">
          <h2 id="owner-home-games">{h.games}</h2>
          <strong>{dataUnavailable ? '—' : <HomeCount value={upcomingCount} suffix={` ${locale === 'tr' ? 'rezervasyon' : locale === 'ar' ? 'مباريات' : 'bookings'}`} locale={locale} />}</strong>
        </section>
      </div>
      <section className="owner-new-section" aria-labelledby="owner-home-today">
        <h2 id="owner-home-today">{h.today}</h2>
        {dataUnavailable ? <p className="owner-new-empty">{t.operationalDataUnavailable}</p> :
          todayBookings.length ? todayBookings.map((booking) => {
            const venue = venues.find((item) => item.id === booking.venue_id);
            const time = new Intl.DateTimeFormat(locale, {
              hour: 'numeric', minute: '2-digit', timeZone: timezoneFor(booking.venue_id),
            }).format(new Date(booking.slot_start));
            const confirmed = booking.status === 'confirmed';
            return <Link key={booking.id} className="owner-new-row" href={`/${locale}/dashboard/bookings`}>
              <strong>{time}</strong>
              <span>{booking.customer_label ?? venue?.display_name ?? t.unknownCustomer}</span>
              <span className={`owner-new-row-status ${confirmed ? 'is-ok' : booking.status === 'receipt_review' ? 'is-warn' : ''}`}>
                {t.status[booking.status as keyof typeof t.status] ?? booking.status}
              </span>
            </Link>;
          }) : <p className="owner-new-empty">{h.noGames}</p>}
      </section>
      <section className="owner-new-section" id="fields" aria-labelledby="owner-home-fields">
        <h2 id="owner-home-fields">{h.field}</h2>
        {venues.map((venue) => {
          const weekday = new Date(`${localDate(now, timezoneFor(venue.id))}T12:00:00Z`).getUTCDay();
          const hours = (hoursResult.data as OpeningHours[] | null)?.find((row) => row.venue_id === venue.id && row.weekday === weekday);
          const hoursLabel = hours?.opens_at && hours.closes_at ? `${locale === 'ar' ? 'مفتوح' : locale === 'tr' ? 'Açık' : 'Open'} ${formatHour(hours.opens_at, locale)} – ${formatHour(hours.closes_at, locale)} · ` : '';
          return <Link key={venue.id} className="owner-new-row owner-new-field-link" href={`/${locale}/dashboard/field`}>
            <strong>{venue.display_name}</strong>
            <span>{hoursLabel}{formatMoney(venue.hourly_price_minor, venue.currency_code, locale)} {locale === 'ar' ? 'للساعة' : locale === 'tr' ? 'saat başına' : 'per hour'}</span>
            <em>{venue.archived_at ? t.archived : venue.publication_status === 'published' ? t.published : t.unpublished}</em>
          </Link>;
        })}
        <Link className="owner-new-row owner-new-add-field" href={`/${locale}/onboarding?new=1`}>{h.addField}</Link>
      </section>
    </main>
  );
}
