import { redirect } from 'next/navigation';
import { ownerContext } from './owner-context';

export default async function OwnerDashboardGate({ children, params }: {
  children: React.ReactNode;
  params: Promise<{ locale: string }>;
}) {
  const { locale: rawLocale } = await params;
  const { locale, fields, error } = await ownerContext(rawLocale);
  if (error) throw new Error('Owner venue access could not be verified');
  if (!fields.length) redirect(`/${locale}/onboarding`);
  return children;
}
