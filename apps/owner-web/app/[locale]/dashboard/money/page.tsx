import { ownerContext, fieldDay } from '../owner-context';
import { MoneyView } from './money-view';
export default async function Money({ params, searchParams }: { params: Promise<{ locale: string }>; searchParams: Promise<{ range?: string; currency?: string }> }) {
  const { locale: raw } = await params; const query = await searchParams;
  const { locale, supabase, fields, error: ownerError } = await ownerContext(raw);
  const currencyChoices = [...new Set(fields.map(field => field.currency))];
  const currency = currencyChoices.includes(query.currency ?? '') ? query.currency! : currencyChoices[0] ?? 'IQD';
  const range = query.range === 'month' ? 'month' : 'week';
  const now = new Date(); const start = new Date(now);
  if (range === 'week') start.setUTCDate(start.getUTCDate() - start.getUTCDay());
  else start.setUTCDate(1);
  start.setUTCHours(0,0,0,0);
  const ids = fields.filter(field => field.currency === currency).map(field => field.id);
  const [events, subscriptions] = await Promise.all([
    ids.length ? supabase.from('booking_payment_events').select('amount_minor,created_at,bookings!inner(venue_id,currency_code)').eq('event_type','funds_verified').in('bookings.venue_id', ids).gte('created_at',start.toISOString()).order('created_at').limit(1000) : Promise.resolve({ data: [], error: null }),
    supabase.rpc('owner_list_field_subscriptions'),
  ]);
  const timezone = fields.find(field => field.currency === currency)?.timezone ?? 'UTC';
  const byDay: Record<string, number> = {};
  const dayCount = range === 'week' ? 7 : new Date(Date.UTC(now.getUTCFullYear(),now.getUTCMonth()+1,0)).getUTCDate();
  for (let offset = 0; offset < dayCount; offset++) { const d = new Date(start); d.setUTCDate(d.getUTCDate()+offset); byDay[fieldDay(d, timezone)] = 0; }
  for (const event of events.data ?? []) { const day = fieldDay(new Date(event.created_at), timezone); if (day in byDay) byDay[day] += event.amount_minor ?? 0; }
  const subscription = (subscriptions.data ?? []).find((row: { venue_id: string }) => ids.includes(row.venue_id)) ?? null;
  const [destinationResult, proofResult] = subscription ? await Promise.all([
    supabase.rpc('owner_get_saha_subscription_destination', { p_venue: subscription.venue_id }),
    supabase.rpc('owner_get_subscription_proof_state', { p_venue: subscription.venue_id }),
  ]) : [{ data: null, error: null }, { data: null, error: null }];
  return <MoneyView locale={locale} range={range} currency={currency} currencies={currencyChoices} days={Object.entries(byDay)} now={now.getTime()}
    subscription={subscription} destination={destinationResult.data?.[0] ?? null} proofs={proofResult.data ?? []}
    error={Boolean(ownerError || events.error || subscriptions.error || destinationResult.error || proofResult.error)} />;
}
