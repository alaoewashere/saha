import { isLocale } from '@saha/localization';
import { notFound, redirect } from 'next/navigation';
import { createSupabaseServerClient } from '../../../lib/supabase/server';
import { OwnerAuthForm } from './owner-auth-form';

export default async function LoginPage({
  params,
  searchParams,
}: {
  params: Promise<{ locale: string }>;
  searchParams: Promise<{ error?: string }>;
}) {
  const { locale } = await params;
  const query = await searchParams;
  if (!isLocale(locale)) notFound();
  const supabase = await createSupabaseServerClient();
  const { data } = await supabase.auth.getUser();
  if (data.user && !data.user.is_anonymous) {
    const { data: sessionActive, error } = await supabase.rpc(
      'touch_current_session',
    );
    if (error)
      return (
        <OwnerAuthForm
          locale={locale}
          initialError="session_check_unavailable"
          currentAccountEmail={data.user.email ?? data.user.phone ?? '—'}
        />
      );
    if (sessionActive === true)
      return (
        <OwnerAuthForm
          locale={locale}
          currentAccountEmail={data.user.email ?? data.user.phone ?? '—'}
        />
      );

    // New owner accounts have no venue membership until an administrator
    // approves their application. They still need access to the applicant flow.
    const { data: memberships, error: membershipError } = await supabase
      .from('venue_memberships')
      .select('venue_id')
      .eq('user_id', data.user.id)
      .is('revoked_at', null)
      .limit(1);
    if (membershipError)
      return (
        <OwnerAuthForm
          locale={locale}
          initialError="session_check_unavailable"
          currentAccountEmail={data.user.email ?? data.user.phone ?? '—'}
        />
      );
    if (!memberships?.length)
      return (
        <OwnerAuthForm
          locale={locale}
          currentAccountEmail={data.user.email ?? data.user.phone ?? '—'}
        />
      );

    return <OwnerAuthForm locale={locale} initialError="session_expired" />;
  }
  if (query.error === 'session_expired') redirect(`/${locale}/login`);
  return (
    <OwnerAuthForm
      locale={locale}
    />
  );
}
