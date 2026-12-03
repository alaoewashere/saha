'use client';

import { useState, type FormEvent } from 'react';
import { useRouter } from 'next/navigation';
import { createSupabaseBrowserClient } from '../lib/supabase/browser';

const copy = {
  en: {
    title: 'Booking payment details',
    intro: 'Customers transfer booking payments directly to this account.',
    savedFromOnboarding: 'These details were saved with your onboarding application and are already visible to Super Admin. You do not need to enter them again. To enable booking payments, activate them here after verifying your phone.',
    holder: 'Account holder name',
    bank: 'Bank name',
    iban: 'IBAN',
    save: 'Save payment details',
    activateSaved: 'Activate saved details',
    saved: 'Payment details saved for this field.',
    saveFailed: 'Payment details could not be saved. Please try again.',
    invalidDetails: 'This IBAN does not pass the country format or checksum check. Copy the complete IBAN from your bank, including its check digits.',
    verificationRequired: 'These details are already saved. Verify your phone before activating them for bookings.',
    ownerAccessRequired: 'This account cannot update payment details for this field. Sign in with the assigned owner account.',
    signInRequired: 'Sign in with the venue owner account before saving payment details.',
    required: 'Complete every field before continuing.',
  },
  tr: {
    title: 'Rezervasyon ödeme bilgileri',
    intro: 'Müşteriler rezervasyon ödemelerini doğrudan bu hesaba gönderir.',
    savedFromOnboarding: 'Bu bilgiler başvurunuzla birlikte kaydedildi ve Super Admin tarafından görülebilir. Yeniden girmeniz gerekmez. Rezervasyon ödemelerini açmak için telefonunuzu doğruladıktan sonra buradan etkinleştirin.',
    holder: 'Hesap sahibi adı',
    bank: 'Banka adı',
    iban: 'IBAN',
    save: 'Ödeme bilgilerini kaydet',
    activateSaved: 'Kaydedilen bilgileri etkinleştir',
    saved: 'Ödeme bilgileri bu saha için kaydedildi.',
    saveFailed: 'Ödeme bilgileri kaydedilemedi. Lütfen tekrar deneyin.',
    invalidDetails: 'Bu IBAN ülke biçimi veya kontrol basamağı doğrulamasını geçemiyor. Kontrol basamakları dâhil IBAN’ın tamamını bankanızdan kopyalayın.',
    verificationRequired: 'Bu bilgiler zaten kayıtlı. Rezervasyonlarda etkinleştirmek için telefonunuzu doğrulayın.',
    ownerAccessRequired: 'Bu hesap bu sahanın ödeme bilgilerini güncelleyemez. Atanmış saha sahibi hesabıyla giriş yapın.',
    signInRequired: 'Ödeme bilgilerini kaydetmek için saha sahibi hesabıyla giriş yapın.',
    required: 'Devam etmeden önce tüm alanları doldurun.',
  },
  ar: {
    title: 'بيانات الدفع للحجوزات',
    intro: 'يحوّل العملاء مبالغ الحجز مباشرة إلى هذا الحساب.',
    savedFromOnboarding: 'حُفظت هذه البيانات مع طلبك ويمكن لمشرف النظام رؤيتها. لا تحتاج إلى إدخالها مجددًا. لتفعيل دفعات الحجز، فعّلها هنا بعد التحقق من هاتفك.',
    holder: 'اسم صاحب الحساب',
    bank: 'اسم المصرف',
    iban: 'رقم IBAN',
    save: 'حفظ بيانات الدفع',
    activateSaved: 'تفعيل البيانات المحفوظة',
    saved: 'حُفظت بيانات الدفع لهذا الملعب.',
    saveFailed: 'تعذر حفظ بيانات الدفع. حاول مجددًا.',
    invalidDetails: 'رقم IBAN لا يطابق صيغة البلد أو أرقام التحقق. انسخ الرقم كاملًا من مصرفك، بما في ذلك أرقام التحقق.',
    verificationRequired: 'هذه البيانات محفوظة بالفعل. تحقّق من هاتفك قبل تفعيلها للحجوزات.',
    ownerAccessRequired: 'لا يمكن لهذا الحساب تحديث بيانات الدفع لهذا الملعب. سجّل الدخول بحساب المالك المعيّن.',
    signInRequired: 'سجّل الدخول بحساب مالك الملعب قبل حفظ بيانات الدفع.',
    required: 'أكمل جميع الحقول قبل المتابعة.',
  },
} as const;

type Locale = keyof typeof copy;

function paymentSaveErrorMessage(error: unknown, locale: Locale) {
  const message =
    error && typeof error === 'object' && 'message' in error
      ? String(error.message)
      : '';
  const t = copy[locale];
  if (message.includes('invalid_venue_payment_details')) return t.invalidDetails;
  if (message.includes('fresh_otp_required')) return t.verificationRequired;
  if (message.includes('venue_owner_or_super_admin_required')) return t.ownerAccessRequired;
  return t.saveFailed;
}

export function PaymentDestinationForm({
  locale,
  venueId,
  initialValues,
  savedFromOnboarding = false,
}: {
  locale: Locale;
  venueId: string;
  initialValues?: { accountHolderName: string; bankName: string; iban: string };
  savedFromOnboarding?: boolean;
}) {
  const t = copy[locale];
  const router = useRouter();
  const [accountHolder, setAccountHolder] = useState(initialValues?.accountHolderName ?? '');
  const [bankName, setBankName] = useState(initialValues?.bankName ?? '');
  const [iban, setIban] = useState(initialValues?.iban ?? '');
  const [busy, setBusy] = useState(false);
  const [notice, setNotice] = useState<{ text: string; error: boolean } | null>(
    null,
  );

  async function saveDetails(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    if (!accountHolder.trim() || !bankName.trim() || !iban.trim()) {
      setNotice({ text: t.required, error: true });
      return;
    }
    setBusy(true);
    setNotice(null);
    try {
      const supabase = createSupabaseBrowserClient();
      const {
        data: { user },
        error: userError,
      } = await supabase.auth.getUser();
      if (userError || !user || user.is_anonymous) {
        setNotice({ text: t.signInRequired, error: true });
        return;
      }

      const { error } = await supabase.rpc('owner_set_venue_payment_details', {
        p_venue_id: venueId,
        p_account_holder_name: accountHolder.trim(),
        p_bank_name: bankName.trim(),
        p_iban: iban.trim(),
        p_reason: 'Owner added or updated booking payment details',
      });
      if (error) {
        setNotice({ text: paymentSaveErrorMessage(error, locale), error: true });
        return;
      }
      setNotice({ text: t.saved, error: false });
      router.refresh();
    } catch (error) {
      setNotice({ text: paymentSaveErrorMessage(error, locale), error: true });
    } finally {
      setBusy(false);
    }
  }

  return (
    <section className="mini-card mt-6">
      <h2>{t.title}</h2>
      <p>{savedFromOnboarding ? t.savedFromOnboarding : t.intro}</p>
      <form
        className="owner-application-form"
        onSubmit={saveDetails}
        autoComplete="off"
      >
        <label>
          {t.holder}
          <input
            name="accountHolder"
            maxLength={120}
            required
            value={accountHolder}
            onChange={(event) => setAccountHolder(event.target.value)}
          />
        </label>
        <label>
          {t.bank}
          <input
            name="bankName"
            maxLength={120}
            required
            value={bankName}
            onChange={(event) => setBankName(event.target.value)}
          />
        </label>
        <label>
          {t.iban}
          <input
            name="iban"
            dir="ltr"
            autoCapitalize="characters"
            spellCheck={false}
            maxLength={34}
            required
            value={iban}
            onChange={(event) => setIban(event.target.value)}
          />
        </label>
        {notice && (
          <p className="auth-feedback" role={notice.error ? 'alert' : 'status'}>
            {notice.text}
          </p>
        )}
        <button className="primary-button" type="submit" disabled={busy}>
          {busy ? '…' : savedFromOnboarding ? t.activateSaved : t.save}
        </button>
      </form>
    </section>
  );
}
