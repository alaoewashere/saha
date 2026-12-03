import { isLocale } from '@saha/localization';
import { notFound, redirect } from 'next/navigation';

const destinations: Record<string, string> = {
  customers: '/people?tab=customers',
  bookings: '/bookings',
  subscriptions: '/money?tab=subscriptions',
  'subscription-payments': '/money?tab=payments',
  disputes: '/support?tab=disputes',
  reviews: '/support?tab=reviews',
  notifications: '/notifications',
  analytics: '/reports',
  'audit-logs': '/reports?tab=activity',
};

export default async function AdminLegacyDestination({
  params,
  searchParams,
}: {
  params: Promise<{ locale: string }>;
  searchParams: Promise<{ module?: string }>;
}) {
  const { locale } = await params;
  if (!isLocale(locale)) notFound();
  const { module } = await searchParams;
  const destination = destinations[module ?? ''];
  if (!destination) notFound();
  redirect(`/${locale}/admin${destination}`);
}
