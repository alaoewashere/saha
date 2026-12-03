'use client';

import { useState, type FormEvent } from 'react';
import { useRouter } from 'next/navigation';
import { createSupabaseBrowserClient } from '../lib/supabase/browser';

type Market = 'IQ' | 'TR';
type Destination = {
  market_id: Market;
  currency_code: string;
  account_holder_name: string;
  bank_name: string;
  iban_last4: string;
  updated_at: string;
} | null;

const copy = {
  en: {
    title: 'Saha subscription receiving accounts',
    body: 'Configure the verified Saha bank account owners use for field subscriptions. IBAN is the only launch method.',
    market: { IQ: 'Iraq · IQD', TR: 'Türkiye · TRY' },
    beneficiary: 'Beneficiary name',
    bank: 'Bank name',
    iban: 'IBAN',
    reason: 'Reason for this change',
    save: 'Save account',
    configured: 'Configured account ending',
    missing: 'No account configured',
    unavailable: 'Account settings are not available yet.',
    saved: 'Receiving account saved.',
    failed: 'Could not save the account. Check the IBAN and try again.',
  },
  tr: {
    title: 'Saha abonelik ödeme hesapları',
    body: 'Saha abonelikleri için işletmecilerin kullanacağı doğrulanmış Saha banka hesabını yapılandırın. İlk sürümde yalnızca IBAN kullanılır.',
    market: { IQ: 'Irak · IQD', TR: 'Türkiye · TRY' },
    beneficiary: 'Hesap sahibi adı',
    bank: 'Banka adı',
    iban: 'IBAN',
    reason: 'Değişiklik nedeni',
    save: 'Hesabı kaydet',
    configured: 'Tanımlı hesap sonu',
    missing: 'Hesap tanımlanmamış',
    unavailable: 'Hesap ayarları henüz kullanılamıyor.',
    saved: 'Alıcı hesabı kaydedildi.',
    failed: 'Hesap kaydedilemedi. IBAN’ı kontrol edip tekrar deneyin.',
  },
  ar: {
    title: 'حسابات استلام اشتراكات Saha',
    body: 'أضف حساب Saha البنكي المعتمد لتحويل اشتراكات الملاعب. طريقة الدفع الوحيدة عند الإطلاق هي IBAN.',
    market: { IQ: 'العراق · IQD', TR: 'تركيا · TRY' },
    beneficiary: 'اسم المستفيد',
    bank: 'اسم البنك',
    iban: 'IBAN',
    reason: 'سبب هذا التغيير',
    save: 'حفظ الحساب',
    configured: 'ينتهي الحساب بـ',
    missing: 'لم يُضف حساب بعد',
    unavailable: 'إعدادات الحساب غير متاحة بعد.',
    saved: 'تم حفظ حساب الاستلام.',
    failed: 'تعذر حفظ الحساب. تحقق من IBAN وحاول مجدداً.',
  },
} as const;

export function SahaSubscriptionDestinations({
  locale,
  destinations,
  available,
}: {
  locale: string;
  destinations: Destination[];
  available: boolean;
}) {
  const t = copy[locale as keyof typeof copy] ?? copy.en;
  const router = useRouter();
  const [busy, setBusy] = useState<Market | null>(null);
  const [message, setMessage] = useState('');

  async function save(event: FormEvent<HTMLFormElement>, market: Market) {
    event.preventDefault();
    if (busy) return;
    const form = new FormData(event.currentTarget);
    const values = {
      p_market_id: market,
      p_account_holder_name: String(form.get('beneficiary') ?? '').trim(),
      p_bank_name: String(form.get('bank') ?? '').trim(),
      p_iban: String(form.get('iban') ?? '').trim(),
      p_reason: String(form.get('reason') ?? '').trim(),
    };
    if (Object.values(values).some((value) => !value)) return;

    setBusy(market);
    setMessage('');
    try {
      const supabase = createSupabaseBrowserClient();
      const { error } = await supabase.rpc(
        'admin_set_saha_subscription_destination',
        values,
      );
      if (error) {
        setMessage(t.failed);
        return;
      }
      event.currentTarget.reset();
      setMessage(t.saved);
      router.refresh();
    } catch {
      setMessage(t.failed);
    } finally {
      setBusy(null);
    }
  }

  return (
    <section className="mini-card auth-form saha-subscription-destinations">
      <h2>{t.title}</h2>
      <p>{t.body}</p>
      {!available ? (
        <p role="status">{t.unavailable}</p>
      ) : (
        <div className="saha-subscription-destination-grid">
          {(['IQ', 'TR'] as const).map((market) => {
            const current = destinations.find((item) => item?.market_id === market);
            return (
              <form key={market} onSubmit={(event) => save(event, market)}>
                <h3>{t.market[market]}</h3>
                {current ? (
                  <p>
                    {current.account_holder_name} · {current.bank_name}<br />
                    {t.configured} •••• {current.iban_last4}
                  </p>
                ) : (
                  <p>{t.missing}</p>
                )}
                <label>
                  {t.beneficiary}
                  <input name="beneficiary" required maxLength={120} autoComplete="off" />
                </label>
                <label>
                  {t.bank}
                  <input name="bank" required maxLength={120} autoComplete="off" />
                </label>
                <label>
                  {t.iban}
                  <input name="iban" required maxLength={40} autoComplete="off" dir="ltr" />
                </label>
                <label>
                  {t.reason}
                  <input name="reason" required maxLength={500} autoComplete="off" />
                </label>
                <button className="secondary-button" disabled={busy !== null}>
                  {busy === market ? '…' : t.save}
                </button>
              </form>
            );
          })}
        </div>
      )}
      {message && <p role="status" aria-live="polite">{message}</p>}
    </section>
  );
}
