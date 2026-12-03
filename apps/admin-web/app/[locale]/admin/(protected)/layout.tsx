import { isLocale } from '@saha/localization';
import { cookies } from 'next/headers';
import { notFound, redirect } from 'next/navigation';
import { createSupabaseServerClient } from '../../../../lib/supabase/server';
import { SessionHeartbeat } from '../../../../components/session-heartbeat';
import { AdminDashboardShell } from '../../../../components/admin-dashboard-shell';
import { isAuthorizedAdminSession } from '../../../../lib/admin-session-authorization.mjs';
import '../../../admin-dashboard.css';

export default async function AdminLayout({
  children,
  params,
}: Readonly<{
  children: React.ReactNode;
  params: Promise<{ locale: string }>;
}>) {
  const { locale } = await params;
  if (!isLocale(locale)) notFound();
  const savedTheme = (await cookies()).get('saha-theme')?.value;
  const initialTheme = savedTheme === 'light' || savedTheme === 'dark' ? savedTheme : 'system';
  const supabase = await createSupabaseServerClient();
  const {
    data: { user },
  } = await supabase.auth.getUser();
  if (!user) redirect(`/${locale}/admin/login`);
  const { data: role, error: roleError } = await supabase
    .from('platform_roles')
    .select('user_id')
    .eq('user_id', user.id)
    .eq('role', 'super_admin')
    .is('revoked_at', null)
    .maybeSingle();
  if (
    !isAuthorizedAdminSession({
      activeRole: Boolean(role),
      roleLookupFailed: Boolean(roleError),
    })
  )
    redirect(`/${locale}/admin/login?error=access_denied`);
  const [applications, proofs] = await Promise.all([
    supabase
      .from('venue_applications')
      .select('id', { count: 'exact', head: true })
      .eq('status', 'submitted'),
    supabase.rpc('admin_list_subscription_payment_proofs'),
  ]);
  const applicationCount = applications.error ? null : applications.count ?? 0;
  const paymentCount = proofs.error
    ? null
    : (proofs.data ?? []).filter((proof: { status?: string }) => proof.status === 'pending').length;
  return (
    <>
      <SessionHeartbeat />
      <AdminDashboardShell
        locale={locale}
        initialTheme={initialTheme}
        applicationCount={applicationCount}
        paymentCount={paymentCount}
      >
        {children}
      </AdminDashboardShell>
    </>
  );
}
