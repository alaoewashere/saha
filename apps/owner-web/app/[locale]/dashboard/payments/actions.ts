'use server';
import { createSupabaseServerClient } from '../../../../lib/supabase/server';

export async function decideReceipt(id: string, decision: 'verify' | 'reject', amount: number | null, reason: string | null) {
  if (!/^[0-9a-f-]{36}$/i.test(id)) return { error: 'Invalid receipt' };
  if (decision === 'verify' && (!Number.isSafeInteger(amount) || (amount ?? 0) <= 0)) return { error: 'Invalid amount' };
  const supabase = await createSupabaseServerClient();
  const { data: { user } } = await supabase.auth.getUser();
  if (!user || (await supabase.rpc('touch_current_session')).data !== true) return { error: 'Session expired' };
  const { data, error } = await supabase.rpc('owner_decide_booking_receipt', {
    p_receipt: id, p_decision: decision, p_reason: reason,
    p_verified_amount_minor: decision === 'verify' ? amount : null,
  });
  return { error: error?.message ?? null, status: typeof data === 'string' ? data : null };
}
