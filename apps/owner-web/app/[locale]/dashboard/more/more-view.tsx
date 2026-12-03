'use client';
import Link from 'next/link';
import { useRouter } from 'next/navigation';
import { useState } from 'react';
import { refText } from '../reference-text';
import { decideBookingChange } from './actions';

type Customer = { customer_name: string; game_count: number };
type Note = { id: string; event_type: string; created_at: string; read_at: string | null };
type Change = { request_id: string; booking_id: string; customer_name: string; old_slot_start: string; new_slot_start: string; old_price_minor: number; new_price_minor: number; price_difference_minor: number; currency_code: string; status: string; requested_at: string };

export function MoreView({ locale, section, customers, changes, notifications, error }: { locale:'en'|'tr'|'ar'; section:string; customers:Customer[]; changes:Change[]; notifications:Note[]; error:boolean }) {
  const router = useRouter(); const t = (s:string) => refText(locale,s); const base=`/${locale}/dashboard/more`;
  const [busy, setBusy] = useState<string | null>(null); const [message, setMessage] = useState('');
  function setTheme(value:string) { window.dispatchEvent(new CustomEvent('saha-owner-theme', { detail: value })); }
  async function decide(row:Change, approve:boolean) {
    if (busy) return; setBusy(row.request_id); setMessage('');
    const result = await decideBookingChange(row.request_id,approve,approve?'Owner approved booking time change':'Owner declined booking time change');
    setBusy(null);
    if (result.error) setMessage(result.error);
    else { setMessage(t(approve?'Booking change accepted':'Booking change declined')); router.refresh(); }
  }
  const title = section==='customers'?'Customers':section==='changes'?'Booking changes':section==='notes'?'Notifications':section==='support'?'Settings and support':'More';
  const changeSubtitle = changes.length ? locale==='ar' ? `بانتظار ${changes.length}` : `${changes.length} ${locale==='tr'?'bekliyor':'waiting'}` : '';
  const eventLabel = (event:string) => t(event==='receipt_submitted'?'A new receipt is waiting':event==='receipt_accepted'?'Booking confirmed':event==='receipt_rejected'?'Customer asked to upload again':event==='booking_change_requested'?'A customer asked to move a game':event==='booking_change_accepted'?'Booking change accepted':event==='booking_change_rejected'?'Booking change declined':'Booking update');
  const formatSlot = (value:string) => new Intl.DateTimeFormat(locale,{dateStyle:'medium',timeStyle:'short'}).format(new Date(value));
  const amount = (value:number,currency:string) => `${currency} ${(currency==='TRY'?value/100:value).toLocaleString(locale==='en'?'en-US':locale)}`;
  return <main className="owner-ref-page owner-new-page-enter">
    <header className="owner-ref-header"><h1>{t(title)}</h1>{section==='customers'&&<p>{t('People who booked your field.')}</p>}</header>
    {section && <Link className="owner-ref-alt owner-ref-back" href={base}>{t('Back')}</Link>}
    {error ? <div className="owner-ref-state" role="alert">{locale==='en'?'Could not load this page.':locale==='tr'?'Bu sayfa yüklenemedi.':'تعذّر تحميل الصفحة.'}<button onClick={()=>router.refresh()}>{t('Back')}</button></div> : section==='customers' ? customers.length ? customers.map((row,index)=><div className="owner-ref-list-row" key={`${row.customer_name}-${index}`}><b>{row.customer_name}</b><span>{row.game_count} {locale==='en'?'games':locale==='tr'?'maç':'مباريات'}</span></div>) : <div className="owner-ref-state">{locale==='en'?'No customers yet.':locale==='tr'?'Henüz müşteri yok.':'لا يوجد زبائن بعد.'}</div>
    : section==='changes' ? changes.length ? changes.map(row=><section className="owner-ref-field-row" key={row.request_id}><h2>{row.customer_name}</h2><p>{formatSlot(row.old_slot_start)} → {formatSlot(row.new_slot_start)}</p><p>{t('Old price')}: {amount(row.old_price_minor,row.currency_code)} · {t('New price')}: {amount(row.new_price_minor,row.currency_code)}</p><p className="owner-ref-muted">{row.price_difference_minor===0?t('No price difference.'):`${t('Price difference')}: ${row.price_difference_minor>0?'+':''}${amount(row.price_difference_minor,row.currency_code)}`}</p><div className="owner-ref-buttons"><button className="owner-ref-go" disabled={busy!==null||row.price_difference_minor!==0} onClick={()=>void decide(row,true)}>{t('Accept')}</button><button className="owner-ref-alt" disabled={busy!==null} onClick={()=>void decide(row,false)}>{t('Decline')}</button></div>{row.price_difference_minor!==0&&<p className="owner-ref-warning">{t('This change needs customer price confirmation before approval.')}</p>}</section>) : <div className="owner-ref-state"><h2>{t('No changes waiting')}</h2></div>
    : section==='notes' ? notifications.length ? notifications.map(note=><div className="owner-ref-list-row" key={note.id}><span>{eventLabel(note.event_type)}</span><time>{new Intl.DateTimeFormat(locale,{dateStyle:'medium',timeStyle:'short'}).format(new Date(note.created_at))}</time></div>) : <div className="owner-ref-state">{locale==='en'?'No notifications yet.':locale==='tr'?'Henüz bildirim yok.':'لا توجد إشعارات بعد.'}</div>
    : section==='support' ? <><section className="owner-ref-field-row"><h3>{t('Language')}</h3><div className="owner-ref-buttons">{[['en','English'],['tr','Türkçe'],['ar','العربية']].map(([value,label])=><Link key={value} className={`owner-ref-chip${locale===value?' selected':''}`} href={`/${value}/dashboard/more?section=support`} onClick={()=>{document.cookie=`saha-locale=${value}; Path=/; SameSite=Lax; Max-Age=31536000`}}>{label}</Link>)}</div></section><section className="owner-ref-field-row"><h3>{locale==='en'?'Theme':locale==='tr'?'Tema':'المظهر'}</h3><div className="owner-ref-buttons">{[['light','Light','Açık','فاتح'],['dark','Dark','Koyu','داكن'],['system','System','Sistem','النظام']].map(([value,en,tr,ar])=><button key={value} className="owner-ref-chip" onClick={()=>setTheme(value)}>{locale==='ar'?ar:locale==='tr'?tr:en}</button>)}</div></section><section className="owner-ref-field-row owner-ref-buttons"><span className="owner-ref-muted">{locale==='en'?'Support phone unavailable.':locale==='tr'?'Destek telefonu mevcut değil.':'رقم الدعم غير متاح.'}</span><Link className="owner-ref-alt" href="/auth/sign-out">{t('Sign out')}</Link></section></>
    : <>{[['customers','Customers','People who booked'],['changes','Booking changes',changeSubtitle],['notes','Notifications',''],['support','Settings and support','']].map(([key,label,description])=><Link className="owner-ref-list-row" key={key} href={`${base}?section=${key}`}><b>{t(label)}</b><span>{description==='People who booked'?t(description):description}</span><strong>›</strong></Link>)}</>}
    {message&&<p role="status" className="owner-ref-muted">{message}</p>}
  </main>;
}
