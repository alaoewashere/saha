import { ownerContext } from '../owner-context';
import { PaymentFlow } from './payment-flow';

export default async function Payments({ params }: { params: Promise<{ locale: string }> }) {
  const { locale: raw } = await params;
  const { locale, supabase, fields, error: ownerError } = await ownerContext(raw);
  const now = new Date().getTime();
  if (!fields.length) return <PaymentFlow locale={locale} receipts={[]} error={Boolean(ownerError)} now={now} />;
  const [result, histories] = await Promise.all([
    supabase.from('booking_receipts')
      .select('id,booking_id,submitted_at,storage_path,bookings!inner(id,venue_id,slot_start,customer_label,currency_code,amount_due_minor,booking_kind)')
      .eq('review_status', 'pending').in('bookings.venue_id', fields.map(field => field.id))
      .order('submitted_at', { ascending: true }).limit(100),
    Promise.all(fields.map(field => supabase.rpc('owner_list_payment_history', { p_venue: field.id }))),
  ]);
  const historyByBooking = new Map<string, {
    customer_name: string; slot_start: string; currency_code: string; expected_amount_minor: number;
    destination_name: string | null; destination_bank: string | null;
  }>();
  for (const history of histories) for (const row of history.data ?? []) historyByBooking.set(row.booking_id, row);
  const receipts = (result.data ?? []).map(row => {
    const booking = Array.isArray(row.bookings) ? row.bookings[0] : row.bookings;
    const history = historyByBooking.get(row.booking_id);
    return { id: row.id, bookingId: row.booking_id, submittedAt: row.submitted_at, path: row.storage_path,
      customer: history?.customer_name ?? booking?.customer_label ?? null, slot: history?.slot_start ?? booking?.slot_start ?? '',
      amount: history?.expected_amount_minor ?? booking?.amount_due_minor ?? 0,
      currency: history?.currency_code ?? booking?.currency_code ?? 'IQD',
      destinationName: history?.destination_name ?? null, destinationBank: history?.destination_bank ?? null,
      timezone: fields.find(field => field.id === booking?.venue_id)?.timezone ?? 'UTC' };
  });
  return <PaymentFlow locale={locale} receipts={receipts} error={Boolean(ownerError || result.error || histories.some(history => history.error))} now={now} />;
}
