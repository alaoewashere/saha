'use server';
import { createSupabaseServerClient } from '../../../../lib/supabase/server';

export async function decideBookingChange(requestId: string, approve: boolean, reason: string) {
  if (!/^[0-9a-f-]{36}$/i.test(requestId) || !reason.trim()) return { error: 'invalid_request' };
  const supabase = await createSupabaseServerClient();
  const { data: { user } } = await supabase.auth.getUser();
  if (!user || (await supabase.rpc('touch_current_session')).data !== true) return { error: 'session_expired' };
  const { data, error } = await supabase.rpc('owner_decide_booking_change', {
    p_request_id: requestId, p_approve: approve, p_reason: reason.trim(),
  });
  return { data, error: error?.message ?? null };
}
