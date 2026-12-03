import { notFound } from 'next/navigation';
import { OwnerShell } from '../../[locale]/dashboard/owner-shell';
import { BookingBoard } from '../../[locale]/dashboard/bookings/booking-board';
import { PaymentFlow } from '../../[locale]/dashboard/payments/payment-flow';
import { FieldEditor } from '../../[locale]/dashboard/field/field-editor';
import { MoneyView } from '../../[locale]/dashboard/money/money-view';
import { MoreView } from '../../[locale]/dashboard/more/more-view';
import { homeCopy } from '../../[locale]/dashboard/home-copy';
export default async function OwnerPreview({ params, searchParams }: { params: Promise<{ locale: string }>; searchParams: Promise<{ screen?: string }> }) {
  if (process.env.NODE_ENV !== 'development') notFound();
  const { locale: raw } = await params; const { screen='home' } = await searchParams;
  if (raw!=='en' && raw!=='tr' && raw!=='ar') notFound();
  const locale=raw;
  const day='2026-11-28'; const days=Array.from({length:7},(_,i)=>{const d=new Date('2026-11-28T12:00:00Z');d.setUTCDate(d.getUTCDate()+i);return d.toISOString().slice(0,10)});
  const slots=Array.from({length:16},(_,i)=>({slot_start:`2026-11-28T${String(i+8).padStart(2,'0')}:00:00Z`,available:i!==2&&i!==3}));
  const content=screen==='bookings' ? <BookingBoard locale={locale} fields={[{id:'00000000-0000-0000-0000-000000000001',name:'Trafford Bernabeu'}]} venue="00000000-0000-0000-0000-000000000001" day={day} days={days} timezone="UTC" slots={slots} bookings={[{id:'00000000-0000-0000-0000-000000000002',slot_start:'2026-11-28T10:00:00Z',slot_end:'2026-11-28T11:00:00Z',status:'confirmed',customer_label:'Ali',booking_kind:'customer',currency_code:'IQD',amount_due_minor:5000}]} blocks={[{id:'00000000-0000-0000-0000-000000000003',slot_start:'2026-11-28T11:00:00Z'}]} error={false}/>
    : screen==='payments' ? <PaymentFlow locale={locale} receipts={[{id:'00000000-0000-0000-0000-000000000004',bookingId:'00000000-0000-0000-0000-000000000005',submittedAt:'2026-11-28T10:00:00Z',path:'fixture.png',customer:'Ahmed K.',slot:'2026-11-29T18:00:00Z',amount:5000,currency:'IQD',destinationName:null,destinationBank:null,timezone:'UTC'}]} error={false} now={new Date('2026-11-28T12:00:00Z').getTime()}/>
    : screen==='field' ? <FieldEditor locale={locale} field={{id:'00000000-0000-0000-0000-000000000001',name:'Trafford Bernabeu',currency:'IQD',price:10000,area:'',description:'',phone:''}} hours={Array.from({length:7},(_,weekday)=>({weekday,opens_at:'08:00',closes_at:'23:00',is_closed:false,is_24_hours:false}))} facilities={['toilets','snacks_drinks','wifi']} photos={[]} account={null} error={false}/>
    : screen==='money' ? <MoneyView locale={locale} range="week" currency="IQD" currencies={['IQD']} days={Array.from({length:7},(_,i)=>{const d=new Date('2026-11-22T12:00:00Z');d.setUTCDate(d.getUTCDate()+i);return [d.toISOString().slice(0,10),[3000,6000,2000,9000,4000,12000,9000][i]] as [string,number]})} subscription={{venue_id:'00000000-0000-0000-0000-000000000001',monthly_price_minor:30000,currency_code:'IQD',lifecycle_status:'trial_active',term_end_at:'2026-12-10T00:00:00Z',grace_ends_at:'2026-12-13T00:00:00Z'}} destination={null} proofs={[]} now={new Date('2026-11-28T12:00:00Z').getTime()} error={false}/>
    : screen==='more' ? <MoreView locale={locale} section="" customers={[]} changes={[]} notifications={[]} error={false}/>
    : <PreviewHome locale={locale}/>;
  return <OwnerShell locale={locale} initialTheme={locale==='en'?'light':'dark'} pendingReceiptCount={2} previewScreen={screen === 'home' || screen === 'bookings' || screen === 'payments' || screen === 'field' || screen === 'money' || screen === 'more' ? screen : 'home'}>{content}</OwnerShell>;
}
function PreviewHome({ locale }: { locale: 'en' | 'tr' | 'ar' }) {
  const h = homeCopy[locale];
  const date = { en: 'Saturday, 28 November', tr: 'Cumartesi, 28 Kasım', ar: 'السبت، 28 تشرين الثاني' }[locale];
  const name = locale === 'ar' ? 'عمر' : 'Omar';
  const today = [
    { time: locale === 'en' ? '6:00 PM' : locale === 'tr' ? '18:00' : '6:00 م', customer: 'Yousif', status: { en: 'Paid', tr: 'Ödendi', ar: 'مدفوع' }[locale], kind: 'is-ok' },
    { time: locale === 'en' ? '7:00 PM' : locale === 'tr' ? '19:00' : '7:00 م', customer: { en: 'Free', tr: 'Boş', ar: 'متاح' }[locale], status: { en: 'Open for booking', tr: 'Rezervasyona açık', ar: 'متاح للحجز' }[locale], kind: '' },
    { time: locale === 'en' ? '9:00 PM' : locale === 'tr' ? '21:00' : '9:00 م', customer: 'Karrar', status: { en: 'Waiting for payment', tr: 'Ödeme bekleniyor', ar: 'بانتظار الدفع' }[locale], kind: 'is-warn' },
  ];
  return <main className="owner-new-home owner-new-page-enter"><header className="owner-new-home-header"><h1>{h.evening}, {name}</h1><p>{date}</p></header>
    <section className="owner-new-hero"><div><h2>{h.attention(2)}</h2><p>{h.checkBank}</p></div><a href={`/${locale}/dashboard/payments`}>{h.checkPayments}</a></section>
    <div className="owner-new-stats"><section className="owner-new-stat"><h2>{h.received}</h2><strong>IQD 395</strong></section><section className="owner-new-stat"><h2>{h.games}</h2><strong>0 {locale === 'en' ? 'bookings' : locale === 'tr' ? 'rezervasyon' : 'مباريات'}</strong></section></div>
    <section className="owner-new-section"><h2>{h.today}</h2>{today.map(row => <div className="owner-new-row" key={row.time}><strong>{row.time}</strong><span>{row.customer}</span><span className={`owner-new-row-status ${row.kind}`}>{row.status}</span></div>)}</section>
    <section className="owner-new-section"><h2>{h.field}</h2><div className="owner-new-row owner-new-field-link"><strong>Trafford Bernabeu</strong><span>8 AM – 11 PM · IQD 10,000 {locale === 'ar' ? 'للساعة' : locale === 'tr' ? 'saat başına' : 'per hour'}</span><em>{locale === 'en' ? 'Published' : locale === 'tr' ? 'Yayında' : 'منشور'}</em></div><div className="owner-new-row owner-new-add-field">{h.addField}</div></section>
  </main>;
}
