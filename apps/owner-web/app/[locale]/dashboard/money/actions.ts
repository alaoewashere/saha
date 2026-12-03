'use server';
import { createSupabaseServerClient } from '../../../../lib/supabase/server';

export async function submitSubscriptionProof(venueId: string, storagePath: string, amount: number) {
  if (!/^[0-9a-f-]{36}$/i.test(venueId) || !Number.isSafeInteger(amount) || amount <= 0) return { error: 'invalid_request' };
  const supabase = await createSupabaseServerClient();
  const { data: { user } } = await supabase.auth.getUser();
  if (!user || (await supabase.rpc('touch_current_session')).data !== true) return { error: 'session_expired' };
  const { data, error } = await supabase.rpc('owner_submit_subscription_payment_proof', {
    p_venue: venueId, p_storage_path: storagePath, p_amount_minor: amount,
  });
  return { data, error: error?.message ?? null };
}
