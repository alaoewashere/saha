'use client';

import { useState, type FormEvent } from 'react';
import { useRouter } from 'next/navigation';
import { uiCopy } from '@saha/ui';
import { createSupabaseBrowserClient } from '../lib/supabase/browser';

export function OwnerPaymentOtpSetting({
  locale,
  initialRequired,
}: {
  locale: string;
  initialRequired: boolean | null;
}) {
  const t = uiCopy(locale);
  const router = useRouter();
  const [required, setRequired] = useState(initialRequired ?? true);
  const [savedRequired, setSavedRequired] = useState(initialRequired);
  const [reason, setReason] = useState('');
  const [busy, setBusy] = useState(false);
  const [message, setMessage] = useState('');
  const [messageType, setMessageType] = useState<'error' | 'success' | null>(
    null,
  );
  const [dialogOpen, setDialogOpen] = useState(false);
  const plain = locale === 'ar'
    ? { title: 'رمز الهاتف للتفاصيل المصرفية', description: 'يدخل أصحاب الملاعب رمزًا يُرسل إلى هواتفهم عند تغيير مكان استلام المدفوعات.', on: 'مطلوب', off: 'غير مطلوب', why: 'لماذا؟ (مطلوب، يُحفظ في السجل)', cancel: 'إلغاء' }
    : locale === 'tr'
      ? { title: 'Banka bilgileri için telefon kodu', description: 'Saha sahipleri, müşterilerin ödeme yaptığı hesabı değiştirirken telefonlarına gönderilen kodu girer.', on: 'Açık', off: 'Kapalı', why: 'Neden? (zorunlu, geçmişe kaydedilir)', cancel: 'İptal' }
      : { title: 'Phone code for bank details', description: 'Owners enter a code sent to their phone when they change where customers pay.', on: 'On', off: 'Off', why: 'Why? (required, saved in the history)', cancel: 'Cancel' };

  async function save(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    const cleanReason = reason.trim();
    if (
      initialRequired === null ||
      savedRequired === required ||
      !cleanReason ||
      busy
    )
      return;

    setBusy(true);
    setMessage('');
    setMessageType(null);
    try {
      const supabase = createSupabaseBrowserClient();
      const { error } = await supabase.rpc(
        'update_owner_payment_details_otp_requirement',
        { p_required: required, p_reason: cleanReason },
      );
      if (error) {
        setMessage(t.ownerPaymentOtpSaveError);
        setMessageType('error');
        return;
      }
      setSavedRequired(required);
      setReason('');
      setMessage(t.ownerPaymentOtpSaved);
      setMessageType('success');
      setDialogOpen(false);
      router.refresh();
    } catch {
      setMessage(t.ownerPaymentOtpSaveError);
      setMessageType('error');
    } finally {
      setBusy(false);
    }
  }

  return (
    <section className="mini-card access-code-panel admin-safety-setting">
      <div><h2>{plain.title}</h2><p>{plain.description}</p></div>
      {initialRequired === null ? (
        <p role="alert">{t.ownerPaymentOtpLoadError}</p>
      ) : (
        <button
          className={`admin-safety-switch${savedRequired ? ' is-on' : ''}`}
          type="button"
          role="switch"
          aria-checked={Boolean(savedRequired)}
          aria-label={plain.title}
          disabled={busy}
          onClick={() => { setRequired(!savedRequired); setReason(''); setDialogOpen(true); }}
        ><span className="sr-only">{savedRequired ? plain.on : plain.off}</span><i aria-hidden="true" /></button>
      )}
      {message && <p role={messageType === 'error' ? 'alert' : 'status'} aria-live="polite">{message}</p>}
      {dialogOpen && <div className="admin-applications-dialog-backdrop" onMouseDown={(event) => event.target === event.currentTarget && setDialogOpen(false)}>
        <section className="admin-applications-dialog admin-entity-dialog admin-safety-dialog" role="dialog" aria-modal="true" aria-labelledby="owner-payment-otp-title">
          <h2 id="owner-payment-otp-title">{required ? t.ownerPaymentOtpRequire : t.ownerPaymentOtpSkip}</h2>
          <p>{plain.description}</p>
          <form className="auth-form" onSubmit={save}>
            <label htmlFor="owner-payment-otp-reason">{plain.why}
              <textarea id="owner-payment-otp-reason" dir="auto" maxLength={500} value={reason} onChange={(event) => setReason(event.target.value)} required disabled={busy} />
            </label>
            {message && <p role={messageType === 'error' ? 'alert' : 'status'} aria-live="polite">{message}</p>}
            <div className="admin-applications-dialog-actions">
              <button className="secondary-button" type="button" disabled={busy} onClick={() => { setDialogOpen(false); setRequired(savedRequired ?? true); }}>{plain.cancel}</button>
              <button className="primary-button" type="submit" disabled={busy || !reason.trim()}>{busy ? t.waiting : t.ownerPaymentOtpSave}</button>
            </div>
          </form>
        </section>
      </div>}
    </section>
  );
}
