import { ownerContext } from '../owner-context';
import { MoreView } from './more-view';
export default async function More({ params, searchParams }: { params: Promise<{ locale: string }>; searchParams: Promise<{ section?: string }> }) {
  const { locale: raw } = await params; const { section } = await searchParams;
  const { locale, supabase, error } = await ownerContext(raw);
  const [customers, changes, notes] = await Promise.all([
    supabase.rpc('owner_list_customers'),
    supabase.rpc('owner_list_booking_change_requests'),
    supabase.rpc('owner_list_notifications'),
  ]);
  return <MoreView locale={locale} section={section ?? ''} customers={customers.data ?? []}
    changes={changes.data ?? []} notifications={notes.data ?? []}
    error={Boolean(error || customers.error || changes.error || notes.error)} />;
}
