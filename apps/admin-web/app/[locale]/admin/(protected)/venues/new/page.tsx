import { isLocale } from '@saha/localization';
import Link from 'next/link';
import { notFound } from 'next/navigation';
import { createSupabaseServerClient } from '../../../../../../lib/supabase/server';
import { createVenue } from '../../actions';
import AdminVenueEditor from '../../../../../../components/admin-venue-editor';

const words = {
  en: { title: 'Add a field', intro: 'Create one independent football-field listing. It will be saved as a draft.', back: 'Back to venues', invalid: 'Check the values and try again.', failed: 'The draft was created, but some details could not be saved. Open the field and try again.' },
  tr: { title: 'Saha ekle', intro: 'Bağımsız bir futbol sahası ilanı oluşturun. Taslak olarak kaydedilir.', back: 'Sahalara dön', invalid: 'Bilgileri kontrol edip tekrar deneyin.', failed: 'Taslak oluşturuldu ancak bazı bilgiler kaydedilemedi. Sahayı açıp tekrar deneyin.' },
  ar: { title: 'إضافة ملعب', intro: 'أنشئ إعلانًا مستقلًا لملعب كرة قدم. سيُحفظ كمسودة.', back: 'العودة إلى الملاعب', invalid: 'تحقق من البيانات وحاول مجددًا.', failed: 'تم إنشاء المسودة، لكن تعذر حفظ بعض التفاصيل. افتح الملعب وحاول مجددًا.' },
} as const;

export default async function NewVenuePage({
  params,
  searchParams,
}: {
  params: Promise<{ locale: string }>;
  searchParams: Promise<{ result?: string }>;
}) {
  const { locale: rawLocale } = await params;
  if (!isLocale(rawLocale)) notFound();
  const locale = rawLocale;
  const t = words[locale];
  const query = await searchParams;
  const supabase = await createSupabaseServerClient();
  const [{ data: markets }, { data: cityRows }] = await Promise.all([
    supabase.from('markets').select('id').eq('is_enabled', true).order('id'),
    supabase.from('cities').select('id,market_id,name_en,name_ar,name_tr').eq('is_enabled', true).order('name_en'),
  ]);
  const cities = (cityRows ?? []).map((city) => ({
    id: city.id,
    marketId: city.market_id,
    name: locale === 'ar' ? city.name_ar : locale === 'tr' ? city.name_tr : city.name_en,
  }));

  return (
    <main className="shell admin-venue-page" dir={locale === 'ar' ? 'rtl' : 'ltr'}>
      <Link className="admin-venue-back" href={`/${locale}/admin/venues`}>‹ {t.back}</Link>
      {query.result === 'invalid' && <p className="admin-venue-feedback is-error" role="alert">{t.invalid}</p>}
      {query.result === 'error' && <p className="admin-venue-feedback is-error" role="alert">{t.failed}</p>}
      <AdminVenueEditor
        locale={locale}
        mode="create"
        action={createVenue}
        markets={markets ?? []}
        cities={cities}
      />
    </main>
  );
}
