import Link from 'next/link';
import { isLocale } from '@saha/localization';
import { notFound } from 'next/navigation';
import { createSupabaseServerClient } from '../../../../../lib/supabase/server';
import { AdminActionForm } from '../../../../../components/admin-action-form';

const copy = {
  en: { title: 'Bookings', all: 'All', submitted: 'Payment sent', confirmed: 'Paid', cancelled: 'Cancelled',
    empty: 'No bookings yet.', reason: 'Reason (required)', reasonHint: 'Write why this decision is needed.',
    confirm: 'Confirm payment', cancel: 'Cancel booking', error: 'This action could not be saved.', loading: 'Saving…',
    customer: 'Customer', field: 'Field', time: 'Booking time', amount: 'Amount due', payment: 'Verified', status: 'Status',
    open: 'Open', held: 'Waiting', rejected: 'Retry period', expired: 'Expired',
    refund: 'Open refund case', refundHint: 'Create a case based on the verified payment. This does not move money.',
    today: 'Today', tomorrow: 'Tomorrow', filters: ['All','Waiting for payment','Paid','Cancelled'] },
  tr: { title: 'Rezervasyonlar', all: 'Tümü', submitted: 'Ödeme gönderildi', confirmed: 'Ödendi', cancelled: 'İptal edildi',
    empty: 'Henüz rezervasyon yok.', reason: 'Neden? (zorunlu)', reasonHint: 'Bu kararın neden gerekli olduğunu yazın.',
    confirm: 'Ödemeyi onayla', cancel: 'Rezervasyonu iptal et', error: 'İşlem kaydedilemedi.', loading: 'Kaydediliyor…',
    customer: 'Müşteri', field: 'Saha', time: 'Rezervasyon zamanı', amount: 'Ödenecek', payment: 'Doğrulanan', status: 'Durum',
    open: 'Aç', held: 'Bekliyor', rejected: 'Tekrar yükleme', expired: 'Süresi doldu',
    refund: 'İade vakası aç', refundHint: 'Doğrulanan ödemeye göre vaka açın. Bu işlem para transferi yapmaz.',
    today: 'Bugün', tomorrow: 'Yarın', filters: ['Tümü','Ödeme bekliyor','Ödendi','İptal edildi'] },
  ar: { title: 'الحجوزات', all: 'الكل', submitted: 'أُرسل الدفع', confirmed: 'مدفوع', cancelled: 'ملغى',
    empty: 'لا توجد حجوزات بعد.', reason: 'السبب (مطلوب)', reasonHint: 'اكتب سبب اتخاذ هذا القرار.',
    confirm: 'تأكيد الدفع', cancel: 'إلغاء الحجز', error: 'تعذر حفظ الإجراء.', loading: 'جارٍ الحفظ…',
    customer: 'العميل', field: 'الملعب', time: 'موعد الحجز', amount: 'المبلغ المستحق', payment: 'المتحقق', status: 'الحالة',
    open: 'فتح', held: 'بانتظار الدفع', rejected: 'فترة إعادة المحاولة', expired: 'منتهي',
    refund: 'فتح حالة استرداد', refundHint: 'أنشئ حالة استنادًا إلى الدفعة المتحقق منها. لا ينقل هذا الإجراء الأموال.',
    today: 'اليوم', tomorrow: 'غدًا', filters: ['الكل','بانتظار الدفع','مدفوع','ملغى'] },
} as const;

type Booking = { booking_id: string; venue_id: string; venue_name: string; market_id: string; currency_code: 'IQD'|'TRY';
  customer_id: string|null; customer_name: string; customer_email: string|null; owner_user_id: string|null; owner_name: string|null;
  booking_status: string; slot_start: string; slot_end: string; price_minor: number|string; amount_due_minor: number|string;
  verified_amount_minor: number|string|null; amount_to_send_minor: number|string|null; payment_option: string|null; created_at: string };

function money(value: number|string|null, currency: string, locale: string) {
  if (value === null) return '—';
  const minor=Number(value); const major=currency==='TRY'?minor/100:minor;
  return new Intl.NumberFormat(locale,{style:'currency',currency,maximumFractionDigits:currency==='TRY'?2:0}).format(major);
}

function slotTime(value: string, market: string, locale: string, today: string, tomorrow: string) {
  const timeZone = market === 'IQ' ? 'Asia/Baghdad' : 'Europe/Istanbul';
  const date = new Date(value);
  const parts = (item: Date) => new Intl.DateTimeFormat('en-CA', { timeZone, year: 'numeric', month: '2-digit', day: '2-digit' }).format(item);
  const now = new Date();
  const dayOffset = Math.round((Date.parse(`${parts(date)}T12:00:00Z`) - Date.parse(`${parts(now)}T12:00:00Z`)) / 86_400_000);
  const dayLabel = dayOffset === 0 ? today : dayOffset === 1 ? tomorrow : new Intl.DateTimeFormat(locale, { weekday: 'short', timeZone }).format(date);
  const timeLabel = new Intl.DateTimeFormat(locale, { hour: 'numeric', minute: '2-digit', timeZone }).format(date);
  return `${dayLabel}, ${timeLabel}`;
}

export default async function AdminBookingsPage({ params, searchParams }: {
  params: Promise<{locale:string}>; searchParams: Promise<{status?:string}>;
}) {
  const {locale: rawLocale}=await params; if(!isLocale(rawLocale)) notFound();
  const locale=rawLocale as 'en'|'tr'|'ar'; const t=copy[locale]; const query=await searchParams;
  const status=['receipt_submitted','confirmed','cancelled'].includes(query.status??'')?query.status!:null;
  const client=await createSupabaseServerClient();
  const {data,error}=await client.rpc('admin_list_bookings',{p_status:status,p_limit:200});
  const rows=(data??[]) as Booking[];
  const states:Record<string,string>={held:t.held,receipt_submitted:t.submitted,confirmed:t.confirmed,cancelled:t.cancelled,rejected:t.rejected,expired:t.expired};
  const choices=[['',t.all],['receipt_submitted',t.filters[1]],['confirmed',t.filters[2]],['cancelled',t.filters[3]]] as const;
  return <main className="shell admin-bookings-page" dir={locale==='ar'?'rtl':'ltr'}>
    <nav className="admin-workspace-tabs" aria-label={t.title}>
      {choices.map(([key,label])=><Link key={key||'all'} href={`/${locale}/admin/bookings${key?`?status=${key}`:''}`} className={status=== (key||null)?'is-active':''}>{label}</Link>)}
    </nav>
    {error ? <section className="admin-state-panel"><h2>{t.title}</h2><p role="status">{t.error}</p></section>
      : rows.length===0 ? <section className="admin-state-panel"><h2>{t.title}</h2><p>{t.empty}</p></section>
      : <section className="admin-workspace-card"><h2>{t.title}</h2><div className="admin-data-list">
        {rows.map((booking)=><details className="admin-reference-record" key={booking.booking_id}>
          <summary className="admin-reference-summary">
            <div><strong>{booking.venue_name}</strong></div>
            <div><p>{booking.customer_name} · {slotTime(booking.slot_start, booking.market_id, locale, t.today, t.tomorrow)} · {money(booking.amount_due_minor,booking.currency_code,locale)}</p></div>
            <div><span className={`admin-status-pill${booking.booking_status==='confirmed'?' is-good':booking.booking_status==='cancelled'?' is-danger':''}`}>{states[booking.booking_status]??booking.booking_status}</span></div>
          </summary>
          <div className="admin-reference-detail">
            <p>{t.customer}: {booking.customer_name}{booking.customer_email?` · ${booking.customer_email}`:''}</p>
            <p>{t.payment}: {money(booking.verified_amount_minor,booking.currency_code,locale)}</p>
            <Link className="admin-inline-link" href={`/${locale}/admin/venues/${booking.venue_id}`}>{t.open} {booking.venue_name}</Link>
          {['receipt_submitted','held','confirmed','rejected'].includes(booking.booking_status)&&<AdminActionForm
            compact rpc="admin_decide_booking" args={{p_booking_id:booking.booking_id}}
            reasonLabel={t.reason} reasonPlaceholder={t.reasonHint} errorText={t.error} loadingText={t.loading}
            choices={booking.booking_status==='receipt_submitted'
              ?[{label:t.confirm,args:{p_decision:'confirm'}},{label:t.cancel,args:{p_decision:'cancel'},tone:'secondary'}]
              :[{label:t.cancel,args:{p_decision:'cancel'},tone:'secondary'}]}
          />}
          {['confirmed','cancelled'].includes(booking.booking_status) && Number(booking.verified_amount_minor ?? 0) > 0 && <>
            <p>{t.refundHint}</p>
            <AdminActionForm compact rpc="admin_create_refund_case" args={{p_booking_id:booking.booking_id}}
              reasonLabel={t.reason} reasonPlaceholder={t.reasonHint} errorText={t.error} loadingText={t.loading}
              amountLabel={t.amount} amountDefault={booking.verified_amount_minor ?? 0} amountCurrency={booking.currency_code}
              amountArgument="p_claimed_amount_minor" amountScale={booking.currency_code==='TRY'?100:1}
              amountStep={booking.currency_code==='TRY'?'0.01':'1'} choices={[{label:t.refund,args:{}}]}/>
          </>}
          </div>
        </details>)}
      </div></section>}
  </main>;
}
