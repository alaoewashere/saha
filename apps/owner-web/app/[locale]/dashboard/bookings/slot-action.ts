'use server';
import { randomUUID } from 'node:crypto';
import { createSupabaseServerClient } from '../../../../lib/supabase/server';

export async function slotAction(input: { kind: 'book' | 'close' | 'open'; venue: string; slot: string; blockId?: string; name?: string }) {
  const client = await createSupabaseServerClient();
  const { data: { user } } = await client.auth.getUser();
  if (!user || (await client.rpc('touch_current_session')).data !== true) return { error: 'session' };
  if (!/^[0-9a-f-]{36}$/i.test(input.venue) || !Number.isFinite(Date.parse(input.slot))) return { error: 'invalid' };
  const membership = await client.from('venue_memberships').select('id').eq('venue_id', input.venue)
    .eq('user_id', user.id).is('revoked_at', null).maybeSingle();
  if (!membership.data) return { error: 'access' };
  if (input.kind === 'book') {
    const name = input.name?.trim() ?? '';
    if (!name || name.length > 120) return { error: 'name' };
    const result = await client.rpc('owner_create_manual_booking', {
      p_venue: input.venue, p_slot: input.slot, p_label: name, p_note: null, p_request_id: randomUUID(),
    });
    return { error: result.error?.message ?? null };
  }
  if (input.kind === 'close') {
    const result = await client.rpc('owner_block_slot', { p_venue: input.venue, p_slot: input.slot, p_reason: 'Closed by owner' });
    return { error: result.error?.message ?? null };
  }
  if (!input.blockId || !/^[0-9a-f-]{36}$/i.test(input.blockId)) return { error: 'invalid' };
  const result = await client.rpc('owner_remove_availability', { p_id: input.blockId, p_kind: 'block' });
  return { error: result.error?.message ?? null };
}
