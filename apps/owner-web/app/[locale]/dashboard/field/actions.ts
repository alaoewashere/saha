'use server';
import { createSupabaseServerClient } from '../../../../lib/supabase/server';
import { revalidatePath } from 'next/cache';

type Hours = { weekday: number; opens_at: string | null; closes_at: string | null; is_closed: boolean; is_24_hours: boolean }[];
async function ownerVenue(venue: string) {
  const supabase = await createSupabaseServerClient();
  const { data: { user } } = await supabase.auth.getUser();
  if (!user || (await supabase.rpc('touch_current_session')).data !== true) return null;
  const { data } = await supabase.from('venue_memberships').select('id').eq('user_id', user.id).eq('venue_id', venue).is('revoked_at', null).maybeSingle();
  return data ? supabase : null;
}
export async function saveField(locale: string, venue: string, value: { area: string; description: string; phone: string; price: number; facilities: string[]; photos: string[]; hours: Hours }) {
  const supabase = await ownerVenue(venue);
  if (!supabase) return { error: 'Owner session unavailable' };
  if (!Number.isSafeInteger(value.price) || value.price <= 0 || value.hours.length !== 7 || value.photos.some(url => !/^https:\/\//.test(url))) return { error: 'Invalid field settings' };
  const { error } = await supabase.rpc('owner_save_venue_profile', { p_venue: venue, p_area: value.area || null, p_description: value.description || null,
    p_phone: value.phone || null, p_hourly_price_minor: value.price, p_facilities: value.facilities,
    p_photo_urls: value.photos, p_hours: value.hours });
  if (!error) revalidatePath(`/${locale}/dashboard/field`);
  return { error: error?.message ?? null };
}
export async function requestFieldChange(venue: string, value: { name: string; address: string; latitude: string; longitude: string; reason: string }) {
  const supabase = await ownerVenue(venue);
  if (!supabase) return { error: 'Owner session unavailable' };
  const { error } = await supabase.rpc('owner_request_venue_change', { p_venue: venue, p_name: value.name || null, p_address: value.address || null,
    p_latitude: value.latitude ? Number(value.latitude) : null, p_longitude: value.longitude ? Number(value.longitude) : null, p_reason: value.reason });
  return { error: error?.message ?? null };
}
