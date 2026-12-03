import { isLocale } from '@saha/localization';
import { notFound } from 'next/navigation';
import { redirect } from 'next/navigation';

export default async function AdminSettingsPage({ params }: { params: Promise<{ locale: string }> }) {
  const { locale: rawLocale } = await params;
  if (!isLocale(rawLocale)) notFound();
  const locale = rawLocale;
  redirect(`/${locale}/admin/markets-cities`);
}
