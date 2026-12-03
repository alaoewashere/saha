'use client';
import Link from 'next/link';
import { useRouter } from 'next/navigation';
import { useState, useTransition } from 'react';
import { refText } from '../reference-text';
import type { OwnerLocale } from '../owner-context';
import { slotAction } from './slot-action';

type Slot = { slot_start: string; available: boolean };
type Booking = { id: string; slot_start: string; slot_end: string; status: string; customer_label: string | null; booking_kind: string; currency_code: string; amount_due_minor: number | null };
type Block = { id: string; slot_start: string };

export function BookingBoard({ locale, fields, venue, day, days, timezone, slots, bookings, blocks, error }: {
  locale: OwnerLocale; fields: { id: string; name: string }[]; venue?: string; day: string; days: string[]; timezone?: string;
  slots: Slot[]; bookings: Booking[]; blocks: Block[]; error: boolean;
}) {
  const router = useRouter();
  const [selected, setSelected] = useState<Slot | null>(null);
  const [name, setName] = useState('');
  const [message, setMessage] = useState('');
  const [pending, startTransition] = useTransition();
  const t = (key: string) => refText(locale, key);
  const time = (instant: string) => new Intl.DateTimeFormat(locale === 'en' ? 'en-US' : locale, { hour: 'numeric', timeZone: timezone ?? 'UTC' }).format(new Date(instant));
  const matchBooking = (slot: Slot) => bookings.find(row => new Date(row.slot_start) <= new Date(slot.slot_start) && new Date(row.slot_end) > new Date(slot.slot_start) && !['cancelled', 'expired'].includes(row.status));
  const matchBlock = (slot: Slot) => blocks.find(row => row.slot_start === slot.slot_start);
  function act(kind: 'book' | 'close' | 'open') {
    if (!selected || !venue) return;
    const block = matchBlock(selected);
    startTransition(async () => {
      const result = await slotAction({ kind, venue, slot: selected.slot_start, blockId: block?.id, name });
      if (result.error) { setMessage(result.error); return; }
      setSelected(null); setName(''); setMessage(''); router.refresh();
    });
  }
  return <main className="owner-ref-page owner-ref-bookings owner-new-page-enter">
    <header className="owner-ref-header"><h1>{t('Bookings')}</h1><p>{t('Tap an hour to add a booking or close it.')}</p></header>
    {fields.length > 1 && <div className="owner-ref-days" aria-label={t('My field')}>{fields.map(field => <Link key={field.id} className={`owner-ref-day${venue === field.id ? ' selected' : ''}`} href={`?venue=${field.id}`}>{field.name}</Link>)}</div>}
    {error ? <div className="owner-ref-state" role="alert"><p>{locale === 'ar' ? 'تعذّر تحميل الساعات.' : locale === 'tr' ? 'Saatler yüklenemedi.' : 'Could not load hours.'}</p><button onClick={() => router.refresh()}>{t('Back')}</button></div> : !fields.length ? <p className="owner-ref-state">{locale === 'ar' ? 'لا يوجد ملعب بعد.' : locale === 'tr' ? 'Henüz saha yok.' : 'No field yet.'}</p> : <>
      <div className="owner-ref-days" role="tablist" aria-label={t('Bookings')}>{days.map((value, index) => {
        const date = new Date(`${value}T12:00:00Z`);
        const label = index === 0 ? (locale === 'en' ? 'Today' : t('Today')) : new Intl.DateTimeFormat(locale, { weekday: 'short', timeZone: 'UTC' }).format(date);
        return <Link role="tab" aria-selected={value === day} key={value} className={`owner-ref-day${value === day ? ' selected' : ''}`} href={`?day=${value}${venue ? `&venue=${venue}` : ''}`}><b>{label}</b><small>{date.getUTCDate()}</small></Link>;
      })}</div>
      {slots.length ? <div className="owner-ref-hours">{slots.map(slot => {
        const booking = matchBooking(slot);
        const block = matchBlock(slot);
        const status = booking ? booking.status === 'confirmed' ? (locale === 'en' ? 'Paid and confirmed' : t('Paid and confirmed')) : booking.status === 'receipt_review' ? t('Waiting for payment') : t('Closed') : block ? t('Closed by you') : slot.available ? t('Free') : t('Closed');
        return <button className="owner-ref-hour" key={slot.slot_start} onClick={() => { setSelected(slot); setMessage(''); }}>
          <b>{time(slot.slot_start)}</b><span className={booking?.status === 'confirmed' ? 'ok' : ''}>{booking?.customer_label ? `${booking.customer_label} · ${status}` : status}</span><span className="owner-ref-muted">{slot.available && !booking && !block ? t('Tap to add') : ''}</span>
        </button>;
      })}</div> : <p className="owner-ref-state">{locale === 'ar' ? 'لا توجد ساعات متاحة في هذا اليوم.' : locale === 'tr' ? 'Bu gün için saat yok.' : 'No hours available for this day.'}</p>}
    </>}
    {selected && <div className="owner-ref-sheet-backdrop" role="presentation" onClick={() => setSelected(null)}><div className="owner-ref-sheet" role="dialog" aria-modal="true" aria-label={time(selected.slot_start)} onClick={event => event.stopPropagation()}>
      <button className="owner-ref-sheet-close" onClick={() => setSelected(null)} aria-label={t('Close')}>×</button><h2>{time(selected.slot_start)}</h2>
      {matchBooking(selected) ? <><p>{matchBooking(selected)?.customer_label ?? (locale === 'en' ? 'Booking' : t('Bookings'))}</p><p className="owner-ref-ok">{matchBooking(selected)?.status === 'confirmed' ? t('Paid and confirmed') : t('Waiting for payment')}</p><p className="owner-ref-muted">{t('To cancel a paid booking, contact SAHA support.')}</p><button className="owner-ref-alt" onClick={() => setSelected(null)}>{t('Close')}</button></> : matchBlock(selected) ? <><p>{t('You closed this hour.')}</p><button className="owner-ref-go" disabled={pending} onClick={() => act('open')}>{t('Open it again')}</button></> : selected.available ? <><p>{t('This hour is free.')}</p><input value={name} onChange={event => setName(event.target.value)} placeholder={locale === 'ar' ? 'اسم الزبون' : locale === 'tr' ? 'Müşteri adı' : 'Customer name'} maxLength={120}/><div className="owner-ref-buttons"><button className="owner-ref-go" disabled={pending || !name.trim()} onClick={() => act('book')}>{t('Add booking')}</button><button className="owner-ref-alt" disabled={pending} onClick={() => act('close')}>{t('Close this hour')}</button></div></> : <p>{t('Closed')}</p>}
      {message && <p role="alert">{message}</p>}
    </div></div>}
  </main>;
}
