import { isLocale } from '@saha/localization';
import { notFound, redirect } from 'next/navigation';
import { createSupabaseServerClient } from '../../../../lib/supabase/server';
import { AdminSignIn } from './sign-in';

export default async function AdminLoginPage({
  params,
}: {
  params: Promise<{ locale: string }>;
}) {
  const { locale } = await params;
  if (!isLocale(locale)) notFound();
  const supabase = await createSupabaseServerClient();
  const {
    data: { user },
  } = await supabase.auth.getUser();
  if (user) {
    const { data: role } = await supabase
      .from('platform_roles')
      .select('user_id')
      .eq('user_id', user.id)
      .eq('role', 'super_admin')
      .is('revoked_at', null)
      .maybeSingle();
    if (role) redirect(`/${locale}/admin`);
  }
  return <AdminSignIn locale={locale} />;
}
