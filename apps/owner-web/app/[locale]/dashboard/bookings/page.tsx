import { ownerContext, fieldDay } from '../owner-context';
import { BookingBoard } from './booking-board';

export default async function Bookings({ params, searchParams }: {
  params: Promise<{ locale: string }>;
  searchParams: Promise<{ day?: string; venue?: string }>;
}) {
  const { locale: rawLocale } = await params;
  const { locale, supabase, fields, error: membershipError } = await ownerContext(rawLocale);
  const query = await searchParams;
  const field = fields.find(row => row.id === query.venue) ?? fields[0];
  if (!field) return <BookingBoard locale={locale} fields={[]} day="" days={[]} slots={[]} bookings={[]} blocks={[]} error={Boolean(membershipError)} />;
  const today = fieldDay(new Date(), field.timezone);
  const days = Array.from({ length: 7 }, (_, offset) => {
    const value = new Date(`${today}T12:00:00Z`);
    value.setUTCDate(value.getUTCDate() + offset);
    return value.toISOString().slice(0, 10);
  });
  const day = days.includes(query.day ?? '') ? query.day! : days[0];
  const start = new Date(`${day}T00:00:00Z`);
  const from = new Date(start.getTime() - 86400000).toISOString();
  const to = new Date(start.getTime() + 2 * 86400000).toISOString();
  const [availability, bookings, blocks] = await Promise.all([
    supabase.rpc('browse_venue_slots', { p_venue: field.id, p_day: day }),
    supabase.from('bookings').select('id,venue_id,slot_start,slot_end,status,customer_label,booking_kind,currency_code,amount_due_minor')
      .eq('venue_id', field.id).gte('slot_start', from).lt('slot_start', to).order('slot_start'),
    supabase.from('venue_slot_blocks').select('id,slot_start').eq('venue_id', field.id).gte('slot_start', from).lt('slot_start', to),
  ]);
  const slotRows = (availability.data ?? []).map((row: { slot_start: string; available: boolean }) => ({ slot_start: row.slot_start, available: Boolean(row.available) }));
  const bookingRows = (bookings.data ?? []).filter(row => fieldDay(new Date(row.slot_start), field.timezone) === day);
  return <BookingBoard locale={locale} fields={fields.map(row => ({ id: row.id, name: row.name }))} venue={field.id}
    day={day} days={days} timezone={field.timezone} slots={slotRows} bookings={bookingRows} blocks={blocks.data ?? []}
    error={Boolean(membershipError || availability.error || bookings.error || blocks.error)} />;
}
