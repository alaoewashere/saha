'use client';
import { useRef, useState } from 'react';
import { useRouter } from 'next/navigation';
import { refText } from '../reference-text';
import { requestFieldChange, saveField } from './actions';
import { createSupabaseBrowserClient } from '../../../../lib/supabase/browser';
type Hour = { weekday: number; opens_at: string | null; closes_at: string | null; is_closed: boolean; is_24_hours: boolean };
type Field = { id: string; name: string; currency: string; price: number; area: string; description: string; phone: string };
type Photo = { photo_url: string | null; storage_path: string | null; position: number };
const FAC = [['Artificial turf','artificial_turf'],['Floodlights','floodlights'],['Toilets','toilets'],['Changing rooms','changing_rooms'],['Snacks & drinks','snacks_drinks'],['Wi-Fi','wifi'],['Parking','free_parking'],['Showers','showers']];
const defaultHours = Array.from({ length: 7 }, (_, weekday) => ({ weekday, opens_at: '08:00', closes_at: '23:00', is_closed: false, is_24_hours: false }));
export function FieldEditor({ locale, field, hours, facilities, photos: initialPhotos, account, error }: { locale: 'en' | 'tr' | 'ar'; field: Field | null; hours: Hour[]; facilities: string[]; photos: Photo[]; account: { account_holder_name: string; bank_name: string; masked_iban: string } | null; error: boolean }) {
  const router = useRouter(); const t = (s: string) => refText(locale, s);
  const [price, setPrice] = useState(field?.price ?? 0); const [days, setDays] = useState<Hour[]>(hours.length === 7 ? hours : defaultHours);
  const [features, setFeatures] = useState(facilities); const [photoList, setPhotoList] = useState(initialPhotos); const [pendingPhotos, setPendingPhotos] = useState<string[]>([]); const [dirty, setDirty] = useState(false); const [sheet, setSheet] = useState<'hours'|'change'|'account'|null>(null);
  const [name, setName] = useState(''); const [address, setAddress] = useState(''); const [reason, setReason] = useState(''); const [message, setMessage] = useState(''); const [busy, setBusy] = useState(false);
  const photoInput = useRef<HTMLInputElement>(null);
  function changeHour(weekday: number, key: 'opens_at'|'closes_at', delta: number) { setDays(old => old.map(day => (weekday === -1 || day.weekday === weekday) ? { ...day, [key]: `${String((Number(day[key]?.slice(0,2) ?? 8) + delta + 24) % 24).padStart(2,'0')}:00` } : day)); setDirty(true); }
  function displayHour(v: string | null) { const h = Number(v?.slice(0,2) ?? 0); if (locale === 'en') return `${h%12 || 12} ${h >= 12 ? 'PM' : 'AM'}`; if (locale === 'ar') return new Intl.DateTimeFormat('ar-IQ-u-nu-latn', { hour: 'numeric', hour12: true, timeZone: 'UTC' }).format(new Date(`2000-01-01T${String(h).padStart(2,'0')}:00:00Z`)); return `${String(h).padStart(2,'0')}:00`; }
  async function save() {
    if (!field || busy) return; setBusy(true);
    const result = await saveField(locale, field.id, { area: field.area, description: field.description, phone: field.phone, price, facilities: features, photos: photoList.filter(p => !p.storage_path).map(p => p.photo_url).filter((p): p is string => !!p), hours: days });
    if (!result.error && pendingPhotos.length) {
      const supabase = createSupabaseBrowserClient();
      for (const path of pendingPhotos) {
        const { error: linkError } = await supabase.rpc('owner_link_venue_photo', { p_venue: field.id, p_storage_path: path });
        if (linkError) { setBusy(false); setMessage(linkError.message); return; }
      }
    }
    setBusy(false); setMessage(result.error ?? t('Saved')); if (!result.error) { setDirty(false); setPendingPhotos([]); router.refresh(); }
  }
  async function uploadPhoto(file?: File) {
    if (!field || !file || busy) return;
    if (!file.type.startsWith('image/') || file.size > 10 * 1024 * 1024) { setMessage(t('Photo file is too large or unsupported.')); return; }
    setBusy(true); setMessage(''); let path = '';
    try {
      const bitmap = await createImageBitmap(file); const canvas = document.createElement('canvas');
      const scale = Math.min(1, 2400 / Math.max(bitmap.width, bitmap.height));
      canvas.width = Math.round(bitmap.width * scale); canvas.height = Math.round(bitmap.height * scale);
      const context = canvas.getContext('2d'); if (!context) throw new Error('photo_processing_failed');
      context.drawImage(bitmap, 0, 0, canvas.width, canvas.height); bitmap.close();
      const blob = await new Promise<Blob>((resolve, reject) => canvas.toBlob(value => value ? resolve(value) : reject(new Error('photo_processing_failed')), 'image/jpeg', .9));
      if (blob.size > 10 * 1024 * 1024) throw new Error('photo_file_too_large');
      const supabase = createSupabaseBrowserClient(); const { data: { user } } = await supabase.auth.getUser();
      if (!user) throw new Error('owner_session_unavailable');
      path = `${user.id}/${field.id}/${crypto.randomUUID()}.jpg`;
      const { error: uploadError } = await supabase.storage.from('venue-onboarding').upload(path, blob, { contentType: 'image/jpeg', upsert: false });
      if (uploadError) throw uploadError;
      const { data: { session } } = await supabase.auth.getSession();
      const scan = await fetch('/api/media/scan-venue-photo', { method: 'POST', headers: { Authorization: `Bearer ${session?.access_token ?? ''}`, 'Content-Type': 'application/json' }, body: JSON.stringify({ venueId: field.id, storagePath: path }) });
      if (!scan.ok) throw new Error('photo_scan_failed');
      const { data: signed } = await supabase.storage.from('venue-onboarding').createSignedUrl(path, 3600);
      if (!signed?.signedUrl) throw new Error('photo_preview_failed');
      setPhotoList(old => [...old, { photo_url: signed.signedUrl, storage_path: path, position: old.length }]);
      setPendingPhotos(old => [...old, path]); setDirty(true);
    } catch (cause) {
      if (path) await createSupabaseBrowserClient().storage.from('venue-onboarding').remove([path]);
      setMessage(cause instanceof Error && cause.message === 'photo_file_too_large' ? t('Photo file is too large or unsupported.') : t('Photo upload failed.'));
    } finally { setBusy(false); }
  }
  async function request() { if (!field || !reason.trim() || (!name.trim() && !address.trim())) return; setBusy(true); const result = await requestFieldChange(field.id, { name, address, latitude:'', longitude:'', reason }); setBusy(false); setMessage(result.error ?? (locale === 'ar' ? 'تم إرسال طلبك' : locale === 'tr' ? 'Talebiniz gönderildi' : 'Request sent')); if (!result.error) setSheet(null); }
  return <main className="owner-ref-page owner-ref-field owner-new-page-enter"><header className="owner-ref-header"><h1>{t('My field')}</h1><p>{t('Change what players see. Nothing is saved until you press Save.')}</p></header>
    {error ? <div className="owner-ref-state" role="alert">{locale === 'ar' ? 'تعذّر تحميل الملعب.' : locale === 'tr' ? 'Saha yüklenemedi.' : 'Could not load field.'}<button onClick={() => router.refresh()}>{t('Back')}</button></div> : !field ? <div className="owner-ref-state">{locale === 'ar' ? 'لا يوجد ملعب بعد.' : locale === 'tr' ? 'Henüz saha yok.' : 'No field yet.'}</div> : <>
      <section className="owner-ref-field-row"><h3>{t('Price for one hour')}</h3><div className="owner-ref-step"><button aria-label="Less" onClick={() => { setPrice(Math.max(1000, price-1000)); setDirty(true); }}>−</button><output>{field.currency} {(field.currency === 'TRY' ? price / 100 : price).toLocaleString(locale === 'en' ? 'en-US' : locale)}</output><button aria-label="More" onClick={() => { setPrice(price+1000); setDirty(true); }}>+</button></div></section>
      {(['opens_at','closes_at'] as const).map((key, i) => <section key={key} className="owner-ref-field-row"><h3>{t(i ? 'Closes at' : 'Opens at')}</h3><div className="owner-ref-step"><button aria-label="Earlier" onClick={() => changeHour(-1,key,-1)}>−</button><output>{displayHour(days[0]?.[key] ?? null)}</output><button aria-label="Later" onClick={() => changeHour(-1,key,1)}>+</button></div></section>)}
      <section className="owner-ref-field-row"><h3>{t('Photos')}</h3><div className="owner-ref-buttons">{photoList.map((photo,i) => <div className="owner-ref-photo" key={photo.storage_path ?? photo.photo_url ?? i}>{photo.photo_url ? <img src={photo.photo_url} alt={`${field.name} ${i+1}`}/> : <span>⚽</span>}</div>)}<button type="button" className="owner-ref-photo" disabled={busy || photoList.length >= 10} onClick={() => photoInput.current?.click()}>{t('+ Add')}</button><input ref={photoInput} type="file" accept="image/jpeg,image/png,image/webp" hidden onChange={event => { void uploadPhoto(event.target.files?.[0]); event.currentTarget.value=''; }}/></div><p className="owner-ref-muted">{t('Players need at least 3 photos.')}</p></section>
      <section className="owner-ref-field-row"><h3>{t('What your field has')}</h3><div className="owner-ref-buttons">{FAC.map(([label,key]) => <button key={key} className={`owner-ref-chip${features.includes(key) ? ' selected' : ''}`} aria-pressed={features.includes(key)} onClick={() => { setFeatures(old => old.includes(key) ? old.filter(v => v!==key) : [...old,key]); setDirty(true); }}>{features.includes(key) ? '✓ ' : ''}{t(label)}</button>)}</div></section>
      <section className="owner-ref-field-row"><h3>{t('Where customers send money')}</h3>{account ? <p><strong>{t('Bank transfer')}</strong><br/>{account.account_holder_name} · {account.bank_name}<br/><span className="owner-ref-muted">{account.masked_iban}</span></p> : <p className="owner-ref-muted">{locale === 'ar' ? 'لم تُضف تفاصيل التحويل بعد.' : locale === 'tr' ? 'Havale bilgileri henüz eklenmedi.' : 'Bank transfer details have not been added.'}</p>}<button className="owner-ref-alt" onClick={() => setSheet('account')}>{t('Change account')}</button></section>
      <section className="owner-ref-field-row"><button className="owner-ref-alt" onClick={() => setSheet('hours')}>{locale === 'ar' ? 'ساعات مختلفة في بعض الأيام' : locale === 'tr' ? 'Bazı günlerde farklı saatler' : 'Different hours on some days'}</button></section>
      <section className="owner-ref-field-row"><button className="owner-ref-alt" onClick={() => setSheet('change')}>{locale === 'ar' ? 'طلب تغيير الاسم أو العنوان أو دبوس الخريطة' : locale === 'tr' ? 'Ad, adres veya harita işareti değişikliği iste' : 'Ask to change name, address or map pin'}</button></section>
      {dirty && <div className="owner-ref-save"><span>{t('You have unsaved changes')}</span><button className="owner-ref-go" onClick={save} disabled={busy}>{t('Save')}</button></div>}
      {sheet && <div className="owner-ref-sheet-backdrop" onClick={() => setSheet(null)}><div className="owner-ref-sheet" role="dialog" aria-modal="true" onClick={e => e.stopPropagation()}><button className="owner-ref-sheet-close" onClick={() => setSheet(null)}>×</button>{sheet === 'hours' ? <><h2>{locale === 'ar' ? 'ساعات مختلفة في بعض الأيام' : locale === 'tr' ? 'Bazı günlerde farklı saatler' : 'Different hours on some days'}</h2>{days.map(day => <div className="owner-ref-day-hours" key={day.weekday}><b>{t(['Sun','Mon','Tue','Wed','Thu','Fri','Sat'][day.weekday])}</b><button onClick={() => changeHour(day.weekday,'opens_at',-1)}>−</button>{displayHour(day.opens_at)}<button onClick={() => changeHour(day.weekday,'opens_at',1)}>+</button><button onClick={() => changeHour(day.weekday,'closes_at',-1)}>−</button>{displayHour(day.closes_at)}<button onClick={() => changeHour(day.weekday,'closes_at',1)}>+</button></div>)}<button className="owner-ref-go" onClick={() => setSheet(null)}>{t('Save')}</button></> : sheet === 'change' ? <><h2>{locale === 'ar' ? 'طلب تغيير بيانات الملعب' : locale === 'tr' ? 'Saha bilgisi değişikliği' : 'Request a field change'}</h2><input placeholder={locale === 'en' ? 'Name' : locale === 'tr' ? 'Ad' : 'الاسم'} value={name} onChange={e => setName(e.target.value)}/><input placeholder={locale === 'en' ? 'Address' : locale === 'tr' ? 'Adres' : 'العنوان'} value={address} onChange={e => setAddress(e.target.value)}/><textarea placeholder={locale === 'en' ? 'Reason' : locale === 'tr' ? 'Neden' : 'السبب'} value={reason} onChange={e => setReason(e.target.value)}/><button className="owner-ref-go" disabled={busy || !reason || (!name && !address)} onClick={request}>{locale === 'en' ? 'Send request' : locale === 'tr' ? 'İsteği gönder' : 'إرسال الطلب'}</button></> : <><h2>{t('Change account')}</h2><p>{locale === 'ar' ? 'يجب التحقق برمز الهاتف أولاً. تواصل مع دعم ساها.' : locale === 'tr' ? 'Önce telefon koduyla doğrulama gerekir. SAHA desteğiyle iletişime geçin.' : 'Phone code verification is required first. Contact SAHA support.'}</p></>}</div></div>}
      {message && <p role="status">{message}</p>}
    </>}
  </main>;
}
