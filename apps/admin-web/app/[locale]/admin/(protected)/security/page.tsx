import { isLocale } from '@saha/localization';
import { notFound } from 'next/navigation';
import { uiCopy } from '@saha/ui';
import { AccessCodeRotation } from '../../../../../components/access-code-rotation';
import { OwnerPaymentOtpSetting } from '../../../../../components/owner-payment-otp-setting';
import { createSupabaseServerClient } from '../../../../../lib/supabase/server';
import { AdminSettingsTabs } from '../../../../../components/admin-settings-tabs';

export default async function AdminSecurityPage({
  params,
}: {
  params: Promise<{ locale: string }>;
}) {
  const { locale } = await params;
  if (!isLocale(locale)) notFound();
  const t = uiCopy(locale);
  const supabase = await createSupabaseServerClient();
  const { data: bookingSettings, error: bookingSettingsError } = await supabase
    .from('booking_platform_settings')
    .select('owner_payment_details_otp_required')
    .eq('id', 1)
    .maybeSingle();
  const ownerPaymentOtpRequired = bookingSettingsError
    ? null
    : bookingSettings?.owner_payment_details_otp_required ?? null;
  return (
    <main className="shell">
      <AdminSettingsTabs locale={locale} active="safety" />
      <header className="page-heading">
        <div>
          <p className="eyebrow">{t.admin}</p>
          <h1>{t.securitySettings}</h1>
          <p>{t.securitySettingsBody}</p>
        </div>
      </header>
      <OwnerPaymentOtpSetting
        locale={locale}
        initialRequired={ownerPaymentOtpRequired}
      />
      <AccessCodeRotation locale={locale} />
    </main>
  );
}
