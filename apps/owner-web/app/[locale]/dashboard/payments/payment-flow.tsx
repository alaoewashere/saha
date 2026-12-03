'use client';
import { useEffect, useState } from 'react';
import { useRouter } from 'next/navigation';
import { createSupabaseBrowserClient } from '../../../../lib/supabase/browser';
import { refText } from '../reference-text';
import { decideReceipt } from './actions';

type Receipt = { id: string; bookingId: string; submittedAt: string; path: string; customer: string | null; slot: string; amount: number; currency: string; destinationName: string | null; destinationBank: string | null; timezone?: string };
function dayNumber(date: Date, timezone: string) {
  const parts = new Intl.DateTimeFormat('en-US', { year: 'numeric', month: '2-digit', day: '2-digit', timeZone: timezone }).formatToParts(date);
  const number = (key: string) => Number(parts.find(part => part.type === key)?.value ?? 0);
  return Date.UTC(number('year'), number('month') - 1, number('day')) / 86400000;
}
function slotLabel(locale: 'en' | 'tr' | 'ar', slot: string, timezone: string, now: number) {
  const date = new Date(slot);
  const difference = dayNumber(date, timezone) - dayNumber(new Date(now), timezone);
  const day = difference === 0 ? { en: 'Today', tr: 'Bugün', ar: 'اليوم' }[locale]
    : difference === 1 ? { en: 'Tomorrow', tr: 'Yarın', ar: 'غدًا' }[locale]
    : new Intl.DateTimeFormat(locale, { weekday: 'long', timeZone: timezone }).format(date);
  const time = new Intl.DateTimeFormat(locale, { hour: 'numeric', timeZone: timezone }).format(date);
  return `${day}, ${time}`;
}
export function PaymentFlow({ locale, receipts, error, now }: { locale: 'en' | 'tr' | 'ar'; receipts: Receipt[]; error: boolean; now: number }) {
  const router = useRouter();
  const [dismissed, setDismissed] = useState<string[]>([]);
  const [step, setStep] = useState<'ask' | 'yes' | 'no' | 'done'>('ask');
  const [amount, setAmount] = useState(() => receipts[0] ? String(receipts[0].currency === 'TRY' ? receipts[0].amount / 100 : receipts[0].amount) : '');
  const [reason, setReason] = useState('');
  const [pending, setPending] = useState(false);
  const [message, setMessage] = useState('');
  const [viewing, setViewing] = useState(false);
  const t = (value: string) => refText(locale, value);
  const remaining = receipts.filter(row => !dismissed.includes(row.id));
  const receipt = remaining[0];
  useEffect(() => {
    const client = createSupabaseBrowserClient();
    const channel = client.channel('owner-receipts').on('postgres_changes', { event: '*', schema: 'public', table: 'booking_receipts' }, () => router.refresh()).subscribe();
    return () => { void client.removeChannel(channel); };
  }, [router]);
  async function submit(decision: 'verify' | 'reject') {
    if (!receipt || pending) return;
    setPending(true); setMessage('');
    const numeric = Number(amount.replaceAll(',', ''));
    const verifiedMinor = receipt.currency === 'TRY' ? Math.round(numeric * 100) : numeric;
    const result = await decideReceipt(receipt.id, decision, decision === 'verify' ? verifiedMinor : null, decision === 'reject' ? reason : null);
    setPending(false);
    if (result.error) { setMessage(result.error); return; }
    if (decision === 'verify' && result.status === 'amount_mismatch_flagged') {
      setMessage(t('The amount differs from the booking total. Check the transfer and enter the exact amount received.'));
      return;
    }
    setStep('done');
    setTimeout(() => { const next = remaining[1]; setAmount(next ? String(next.currency === 'TRY' ? next.amount / 100 : next.amount) : ''); setDismissed(value => [...value, receipt.id]); setStep('ask'); setReason(''); router.refresh(); }, 1650);
  }
  return <main className="owner-ref-page owner-new-page-enter"><header className="owner-ref-header"><h1>{t('Payments')}</h1><p>{remaining.length ? `${remaining.length} ${locale === 'ar' ? 'بانتظار المراجعة' : locale === 'tr' ? 'bekliyor' : 'waiting'}` : t('Receipts customers send you.')}</p></header>
    {error ? <div className="owner-ref-state" role="alert">{locale === 'ar' ? 'تعذّر تحميل الدفعات.' : locale === 'tr' ? 'Ödemeler yüklenemedi.' : 'Could not load payments.'}<button onClick={() => router.refresh()}>{t('Back')}</button></div> : !receipt ? <div className="owner-ref-state"><Check /><h2>{t('All payments are checked')}</h2><p>{t('New receipts will appear here.')}</p></div> : <section className="owner-ref-payment">
      <h2>{receipt.customer || t('Bookings')} · {slotLabel(locale, receipt.slot, receipt.timezone ?? 'UTC', now)}</h2>
      <div className="owner-ref-receipt" dir="ltr">{locale === 'ar' ? 'إيصال' : locale === 'tr' ? 'DEKONT' : 'RECEIPT'}<hr/>{(receipt.destinationName || receipt.destinationBank) && <>{t('Transfer to')}<br/>{[receipt.destinationName, receipt.destinationBank].filter(Boolean).join(' · ')}<hr/></>}{locale === 'ar' ? 'المبلغ' : locale === 'tr' ? 'Tutar' : 'Amount'}<br/><strong>{receipt.currency} {(receipt.currency === 'TRY' ? receipt.amount / 100 : receipt.amount).toLocaleString('en-US')}</strong><hr/>{locale === 'ar' ? 'الحالة: أرسله الزبون' : locale === 'tr' ? 'Durum: müşteri gönderdi' : 'Status: sent by customer'}</div>
      <button className="owner-ref-alt" onClick={() => setViewing(true)}>{t('View receipt')}</button>
      {step === 'ask' && <><h2 className="owner-ref-question">{t('Did the money arrive in your bank account?')}</h2><div className="owner-ref-buttons"><button className="owner-ref-go" onClick={() => setStep('yes')}>{t('Yes, it arrived')}</button><button className="owner-ref-alt" onClick={() => setStep('no')}>{t('No, it did not')}</button></div></>}
      {step === 'yes' && <><h2 className="owner-ref-question">{t('How much did you receive?')}</h2><input inputMode="decimal" aria-label={t('How much did you receive?')} value={amount} onChange={e => setAmount(e.target.value)} /><p className="owner-ref-muted">{receipt.currency}</p><div className="owner-ref-buttons"><button className="owner-ref-go" disabled={pending || !/^\d[\d,]*(?:\.\d{1,2})?$/.test(amount)} onClick={() => submit('verify')}>{t('Confirm payment')}</button><button className="owner-ref-alt" onClick={() => setStep('ask')}>{t('Back')}</button></div></>}
      {step === 'no' && <><h2 className="owner-ref-question">{t('What was wrong?')}</h2><div className="owner-ref-buttons">{['Money did not arrive', 'Wrong amount', 'Receipt is not clear'].map(value => <button key={value} className={`owner-ref-chip${reason === value ? ' selected' : ''}`} onClick={() => setReason(value)}>{t(value)}</button>)}</div><div className="owner-ref-buttons"><button className="owner-ref-go" disabled={pending || !reason} onClick={() => submit('reject')}>{t('Ask for a new receipt')}</button><button className="owner-ref-alt" onClick={() => setStep('ask')}>{t('Back')}</button></div></>}
      {step === 'done' && <div className="owner-ref-state"><Check /><h2>{t('Booking confirmed')}</h2></div>}
      {message && <p role="alert" className="owner-ref-error">{message}</p>}
      {viewing && <div className="owner-ref-sheet-backdrop" onClick={() => setViewing(false)}><div className="owner-ref-sheet owner-ref-viewer" role="dialog" aria-modal="true" aria-label={t('View receipt')} onClick={event => event.stopPropagation()}><button className="owner-ref-sheet-close" onClick={() => setViewing(false)} aria-label={t('Close')}>×</button><h2>{t('View receipt')}</h2>{receipt.path.toLowerCase().endsWith('.pdf') ? <iframe title={t('View receipt')} src={`/auth/receipt?id=${receipt.id}`} /> : <img alt={t('View receipt')} src={`/auth/receipt?id=${receipt.id}`} />}</div></div>}
    </section>}
  </main>;
}
function Check() { return <svg className="owner-ref-check" viewBox="0 0 120 120" aria-hidden="true"><circle cx="60" cy="60" r="54"/><path d="M36 62l16 16 32-34"/></svg>; }
