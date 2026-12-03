import { cache } from 'react';
import { isLocale } from '@saha/localization';
import { notFound, redirect } from 'next/navigation';
import { createSupabaseServerClient } from '../../../lib/supabase/server';

export type OwnerLocale = 'en' | 'tr' | 'ar';
export type OwnerField = { id: string; name: string; market: string; currency: string; price: number; timezone: string; publication: string; archivedAt: string | null };

export const ownerContext = cache(async (rawLocale: string) => {
  if (!isLocale(rawLocale)) notFound();
  const locale = rawLocale as OwnerLocale;
  const supabase = await createSupabaseServerClient();
  const { data: { user } } = await supabase.auth.getUser();
  if (!user) redirect(`/${locale}/login`);
  const { data: active } = await supabase.rpc('touch_current_session');
  if (active !== true) redirect(`/${locale}/login`);
  const memberships = await supabase.from('venue_memberships')
    .select('venue_id,venues!inner(id,display_name,market_id,currency_code,hourly_price_minor,publication_status,archived_at)')
    .eq('user_id', user.id).is('revoked_at', null);
  const fields: OwnerField[] = (memberships.data ?? []).flatMap(row => {
    const venue = Array.isArray(row.venues) ? row.venues[0] : row.venues;
    return venue ? [{ id: row.venue_id, name: venue.display_name, market: venue.market_id,
      currency: venue.currency_code, price: venue.hourly_price_minor,
      timezone: venue.market_id === 'IQ' ? 'Asia/Baghdad' : 'Europe/Istanbul',
      publication: venue.publication_status, archivedAt: venue.archived_at }] : [];
  });
  return { locale, supabase, user, fields, error: memberships.error };
});

export function fieldDay(date: Date, timeZone: string) {
  const parts = new Intl.DateTimeFormat('en-CA', { year: 'numeric', month: '2-digit', day: '2-digit', timeZone }).formatToParts(date);
  const d = Object.fromEntries(parts.map(part => [part.type, part.value]));
  return `${d.year}-${d.month}-${d.day}`;
}
