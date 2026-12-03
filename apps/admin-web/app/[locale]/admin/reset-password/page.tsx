import { isLocale } from '@saha/localization';
import { notFound } from 'next/navigation';
import { AuthFrame } from '@saha/ui';
import { AdminPasswordRecovery } from './password-recovery';

export default async function AdminResetPasswordPage({
  params,
  searchParams,
}: {
  params: Promise<{ locale: string }>;
  searchParams: Promise<{ recovery?: string }>;
}) {
  const [{ locale }, query] = await Promise.all([params, searchParams]);
  if (!isLocale(locale)) notFound();
  return (
    <AuthFrame locale={locale} admin>
      <AdminPasswordRecovery
        locale={locale}
        initialRecovery={query.recovery === 'ready' || query.recovery === 'invalid' ? query.recovery : null}
      />
    </AuthFrame>
  );
}
