import { ownerContext } from '../owner-context';
import { FieldEditor } from './field-editor';
export default async function MyField({ params }: { params: Promise<{ locale: string }> }) {
  const { locale: raw } = await params;
  const { locale, supabase, fields, error } = await ownerContext(raw);
  const field = fields[0];
  if (!field) return <FieldEditor locale={locale} field={null} hours={[]} facilities={[]} photos={[]} account={null} error={Boolean(error)} />;
  const [details, hours, facilities, photoRows, account] = await Promise.all([
    supabase.from('venues').select('area,description,contact_phone').eq('id', field.id).single(),
    supabase.from('venue_opening_hours').select('weekday,opens_at,closes_at,is_closed,is_24_hours').eq('venue_id', field.id).order('weekday'),
    supabase.from('venue_facilities').select('label').eq('venue_id', field.id),
    supabase.from('venue_photos').select('photo_url,storage_path,position').eq('venue_id', field.id).order('position'),
    supabase.rpc('owner_get_venue_payment_details', { p_venue: field.id }),
  ]);
  const photos = await Promise.all((photoRows.data ?? []).map(async photo => {
    if (!photo.storage_path) return photo;
    const { data } = await supabase.storage.from('venue-onboarding').createSignedUrl(photo.storage_path, 3600);
    return { ...photo, photo_url: data?.signedUrl ?? null };
  }));
  return <FieldEditor locale={locale} field={{ ...field, area: details.data?.area ?? '', description: details.data?.description ?? '', phone: details.data?.contact_phone ?? '' }}
    hours={hours.data ?? []} facilities={(facilities.data ?? []).map(row => row.label)} photos={photos} account={account.data?.[0] ?? null}
    error={Boolean(error || details.error || hours.error || facilities.error || photoRows.error || account.error)} />;
}
