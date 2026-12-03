import { isLocale } from '@saha/localization';
import Link from 'next/link';
import { notFound } from 'next/navigation';
import { createSupabaseServerClient } from '../../../../../../lib/supabase/server';
import { adminSaveVenueProfile, assignVenueOwner, publishVenuePhotos } from '../../actions';
import AdminVenueEditor from '../../../../../../components/admin-venue-editor';
import AdminVenueMediaRelease from '../../../../../../components/admin-venue-media-release';

const copy = {
  en: {
    title: 'Field details', back: 'Venues', owner: 'Assigned owner', noOwner: 'No owner assigned', assign: 'Assign owner', email: 'Owner email', reason: 'Assignment reason', submit: 'Invite and assign', created: 'Draft field created.', invited: 'Invitation sent and owner assigned.', associated: 'Existing verified account assigned.', unverified: 'This email is already connected to an unverified account. Ask the account holder to finish verification, then retry.', invalid: 'Check the values and try again.', saved: 'Field details saved.', saveError: 'Venue details could not be saved. Check the fields and try again.', saveHoursConflict: 'Opening hours conflicted with another save. Refresh the page and try again.', inviteConfig: 'Owner invitation needs server-side SUPABASE_SECRET_KEY and OWNER_APP_URL configuration.', inviteFailed: 'The invitation could not be sent. Check Auth email delivery settings.', assignmentFailed: 'The invitation was sent, but assignment failed. Check the venue before retrying.', failed: 'Could not load this field.', notFound: 'Field not found.', status: 'Publication status', inApp: 'Visible in customer app', notInApp: 'Not in customer app', photos: 'Photos', facilities: 'Facilities', hours: 'Opening hours', subscription: 'Subscription', unavailable: 'Not available in the connected backend yet.', privatePhotos: 'Private photos can be previewed by Super Admin. They are not delivered to the customer app until media validation and publication are configured.', archived: 'This venue is archived. Its app listing and details are read only; its booking and payment history is retained.', subscriptionMissing: 'Subscription record is missing.', pendingActivation: 'Pending activation', monthly: 'per month',
  },
  tr: {
    title: 'Saha ayrıntıları', back: 'Sahalar', owner: 'Atanmış işletmeci', noOwner: 'İşletmeci atanmamış', assign: 'İşletmeci ata', email: 'İşletmeci e-postası', reason: 'Atama gerekçesi', submit: 'Davet et ve ata', created: 'Taslak saha oluşturuldu.', invited: 'Davet gönderildi ve işletmeci atandı.', associated: 'Doğrulanmış mevcut hesap atandı.', unverified: 'Bu e-posta doğrulanmamış bir hesaba bağlı. Hesap sahibinden doğrulamayı tamamlamasını isteyip yeniden deneyin.', invalid: 'Bilgileri kontrol edip tekrar deneyin.', saved: 'Saha bilgileri kaydedildi.', saveError: 'Saha bilgileri kaydedilemedi. Alanları kontrol edip tekrar deneyin.', saveHoursConflict: 'Çalışma saatleri başka bir kayıtla çakıştı. Sayfayı yenileyip tekrar deneyin.', inviteConfig: 'İşletmeci daveti için sunucuda SUPABASE_SECRET_KEY ve OWNER_APP_URL gerekir.', inviteFailed: 'Davet gönderilemedi. Auth e-posta teslimat ayarlarını kontrol edin.', assignmentFailed: 'Davet gönderildi ancak atama başarısız oldu. Yeniden denemeden önce sahayı kontrol edin.', failed: 'Saha yüklenemedi.', notFound: 'Saha bulunamadı.', status: 'Yayın durumu', inApp: 'Müşteri uygulamasında yayında', notInApp: 'Müşteri uygulamasında değil', photos: 'Fotoğraflar', facilities: 'Olanaklar', hours: 'Çalışma saatleri', subscription: 'Abonelik', unavailable: 'Bağlı arka uçta henüz kullanılamıyor.', privatePhotos: 'Özel fotoğraflar Super Admin tarafından görüntülenebilir. Medya doğrulama ve yayın akışı kurulana kadar müşteri uygulamasına gönderilmez.', archived: 'Bu saha arşivlendi. Uygulama kaydı ve ayrıntıları salt okunur; rezervasyon ve ödeme geçmişi korunur.', subscriptionMissing: 'Abonelik kaydı bulunamadı.', pendingActivation: 'Etkinleştirme bekliyor', monthly: 'aylık',
  },
  ar: {
    title: 'تفاصيل الملعب', back: 'الملاعب', owner: 'المالك المعين', noOwner: 'لم يُعيّن مالك', assign: 'تعيين مالك', email: 'بريد المالك', reason: 'سبب التعيين', submit: 'إرسال الدعوة والتعيين', created: 'تم إنشاء الملعب كمسودة.', invited: 'أُرسلت الدعوة وعُيّن المالك.', associated: 'تم تعيين الحساب الحالي الموثق.', unverified: 'هذا البريد مرتبط بحساب غير موثق. اطلب من صاحبه إكمال التوثيق ثم أعد المحاولة.', invalid: 'تحقق من البيانات وحاول مجددًا.', saved: 'تم حفظ تفاصيل الملعب.', saveError: 'تعذر حفظ تفاصيل الملعب. تحقق من البيانات وحاول مجدداً.', saveHoursConflict: 'تعارضت ساعات العمل مع عملية حفظ أخرى. حدّث الصفحة وحاول مجدداً.', inviteConfig: 'تتطلب دعوة المالك إعداد SUPABASE_SECRET_KEY وOWNER_APP_URL على الخادم.', inviteFailed: 'تعذر إرسال الدعوة. تحقق من إعدادات بريد Auth.', assignmentFailed: 'أُرسلت الدعوة لكن تعذر التعيين. تحقق من الملعب قبل إعادة المحاولة.', failed: 'تعذر تحميل الملعب.', notFound: 'الملعب غير موجود.', status: 'حالة النشر', inApp: 'ظاهر في تطبيق العملاء', notInApp: 'غير ظاهر في تطبيق العملاء', photos: 'الصور', facilities: 'المرافق', hours: 'ساعات العمل', subscription: 'الاشتراك', unavailable: 'غير متاح بعد في الواجهة الخلفية المتصلة.', privatePhotos: 'يمكن للمسؤول معاينة الصور الخاصة. لن تظهر في تطبيق العملاء حتى إعداد التحقق من الوسائط والنشر.', archived: 'تمت أرشفة هذا الملعب. إدراجه وتفاصيله للقراءة فقط، مع الاحتفاظ بسجلات الحجز والدفع.', subscriptionMissing: 'سجل الاشتراك غير موجود.', pendingActivation: 'بانتظار التفعيل', monthly: 'شهريًا',
  },
} as const;

const subscriptionStatusLabels = {
  en: { scheduled: 'Scheduled', trial_active: 'Trial active', active_paid: 'Active', grace: 'Payment grace period', expired_restricted: 'Restricted', archived: 'Archived' },
  tr: { scheduled: 'Planlandı', trial_active: 'Deneme etkin', active_paid: 'Etkin', grace: 'Ödeme ek süresi', expired_restricted: 'Kısıtlandı', archived: 'Arşivlendi' },
  ar: { scheduled: 'مجدول', trial_active: 'التجربة نشطة', active_paid: 'نشط', grace: 'فترة سماح للدفع', expired_restricted: 'مقيّد', archived: 'مؤرشف' },
} as const;

const mediaReleaseResultCopy = {
  en: {
    photos_published: 'Reviewed photos are now available in the customer app.',
    photos_published_cleanup_pending: 'Photos are live, but an older public copy could not be removed.',
    media_unavailable: 'Photo release is not configured yet. Apply the Development media migration first.',
    media_scanner_unavailable: 'Automatic photo scanning is unavailable. Photos remain private; try again when the scanner is available.',
    media_malware_detected: 'A photo was blocked by the automatic security scan. Nothing was published.',
    media_missing: 'No private uploaded photos are available to release.',
    media_invalid: 'A photo failed its file type or size check. Nothing was added to the customer listing.',
  },
  tr: {
    photos_published: 'İncelenen fotoğraflar artık müşteri uygulamasında kullanılabilir.',
    photos_published_cleanup_pending: 'Fotoğraflar yayında ancak eski bir herkese açık kopya silinemedi.',
    media_unavailable: 'Fotoğraf yayınlama henüz yapılandırılmadı. Önce Development medya migrationını uygulayın.',
    media_scanner_unavailable: 'Otomatik fotoğraf taraması kullanılamıyor. Fotoğraflar gizli kaldı; tarayıcı hazır olduğunda tekrar deneyin.',
    media_malware_detected: 'Bir fotoğraf otomatik güvenlik taramasında engellendi. Hiçbir şey yayınlanmadı.',
    media_missing: 'Yayınlanacak özel yüklenmiş fotoğraf bulunamadı.',
    media_invalid: 'Bir fotoğraf dosya türü veya boyut kontrolünü geçemedi. Müşteri kaydına hiçbir şey eklenmedi.',
  },
  ar: {
    photos_published: 'أصبحت الصور التي تمت مراجعتها متاحة الآن في تطبيق العملاء.',
    photos_published_cleanup_pending: 'الصور منشورة لكن تعذر حذف نسخة عامة قديمة.',
    media_unavailable: 'نشر الصور غير مهيأ بعد. طبّق ترحيل الوسائط على Development أولاً.',
    media_scanner_unavailable: 'الفحص التلقائي للصور غير متاح. بقيت الصور خاصة؛ حاول مجدداً عند توفر الفاحص.',
    media_malware_detected: 'تم حظر صورة بواسطة فحص الأمان التلقائي. لم يتم نشر أي شيء.',
    media_missing: 'لا توجد صور خاصة مرفوعة للنشر.',
    media_invalid: 'لم تجتز صورة فحص نوع الملف أو حجمه. لم تتم إضافة شيء إلى سجل العملاء.',
  },
} as const;

export default async function VenueDetailPage({
  params,
  searchParams,
}: {
  params: Promise<{ locale: string; venueId: string }>;
  searchParams: Promise<{ created?: string; result?: string }>;
}) {
  const { locale: rawLocale, venueId } = await params;
  if (!isLocale(rawLocale)) notFound();
  const locale = rawLocale;
  const t = copy[locale];
  const query = await searchParams;
  const supabase = await createSupabaseServerClient();
  const venueResult = await supabase.from('venues').select('id,market_id,city_id,display_name,area,address,latitude,longitude,description,contact_phone,currency_code,hourly_price_minor,publication_status,archived_at').eq('id', venueId).maybeSingle();
  if (venueResult.error) return <main className="shell"><p role="alert">{t.failed}</p></main>;
  if (!venueResult.data) notFound();
  const [cityResult, membershipResult, photoResult, facilityResult, hoursResult, publicMediaResult] = await Promise.all([
    supabase.from('cities').select('id,name_en,name_ar,name_tr').eq('id', venueResult.data.city_id).maybeSingle(),
    supabase.from('venue_memberships').select('user_id,active_from').eq('venue_id', venueId).is('revoked_at', null).order('active_from', { ascending: false }).limit(1).maybeSingle(),
    supabase.from('venue_photos').select('id,photo_url,storage_path,caption,position').eq('venue_id', venueId).order('position'),
    supabase.from('venue_facilities').select('label').eq('venue_id', venueId).order('label'),
    supabase.from('venue_opening_hours').select('weekday,opens_at,closes_at,is_closed,is_24_hours').eq('venue_id', venueId).order('weekday'),
    supabase.from('venue_public_media').select('venue_photo_id,venue_id,public_url,position').eq('venue_id', venueId).order('position'),
  ]);
  const venue = venueResult.data;
  const subscriptionResult = await supabase.rpc('admin_list_field_subscriptions');
  const subscription = (subscriptionResult.data ?? []).find((item: {venue_id:string}) => item.venue_id === venue.id) as {monthly_price_minor:number|string;currency_code:string;lifecycle_status:string}|undefined;
  const subscriptionStatus = subscription
    ? subscriptionStatusLabels[locale][subscription.lifecycle_status as keyof typeof subscriptionStatusLabels.en] ?? t.pendingActivation
    : t.subscriptionMissing;
  const hours = (hoursResult.data ?? []).map((row) => ({
    weekday: row.weekday,
    is_closed: row.is_closed,
    is_24_hours: row.is_24_hours,
    opens_at: row.opens_at ?? '09:00',
    closes_at: row.closes_at ?? '17:00',
  }));
  const storedPhotoPaths = (photoResult.data ?? []).flatMap((row) => row.storage_path ? [row.storage_path] : []);
  const signedResult = storedPhotoPaths.length
    ? await supabase.storage.from('venue-onboarding').createSignedUrls(storedPhotoPaths, 900)
    : { data: [], error: null };
  const signedByPath = new Map((signedResult.data ?? []).map((item) => [item.path, item.signedUrl]));
  const photos = (photoResult.data ?? []).map((row) => ({
    url: row.storage_path ? signedByPath.get(row.storage_path) ?? null : row.photo_url,
    path: row.storage_path,
    label: row.caption ?? venue.display_name,
  }));
  const releasedPhotoCount = publicMediaResult.error ? 0 : publicMediaResult.data?.length ?? 0;
  const currentPhotoRows = photoResult.data ?? [];
  const releasedPhotoRows = publicMediaResult.error ? [] : publicMediaResult.data ?? [];
  const allCurrentPhotosReleased = currentPhotoRows.length > 0
    && currentPhotoRows.length === releasedPhotoRows.length
    && currentPhotoRows.every((photo) => photo.storage_path !== null
      && releasedPhotoRows.some((released) => released.venue_photo_id === photo.id && released.position === photo.position));
  let ownerLabel = membershipResult.data?.user_id ?? t.noOwner;
  if (membershipResult.data?.user_id && process.env.SUPABASE_SECRET_KEY && process.env.NEXT_PUBLIC_SUPABASE_URL) {
    const { createClient } = await import('@supabase/supabase-js');
    const authAdmin = createClient(process.env.NEXT_PUBLIC_SUPABASE_URL, process.env.SUPABASE_SECRET_KEY, { auth: { autoRefreshToken: false, persistSession: false } });
    const { data } = await authAdmin.auth.admin.getUserById(membershipResult.data.user_id);
    if (data.user?.email) ownerLabel = data.user.email;
  }
  const resultCopy: Record<string, string> = {
    invited: t.invited,
    associated: t.associated,
    existing_unverified: t.unverified,
    invalid: t.invalid,
    saved: t.saved,
    save_error: t.saveError,
    opening_hours_conflict: t.saveHoursConflict,
    invite_not_configured: t.inviteConfig,
    invite_failed: t.inviteFailed,
    assignment_failed: t.assignmentFailed,
    archived: t.archived,
    photos_published: mediaReleaseResultCopy[locale].photos_published,
    photos_published_cleanup_pending: mediaReleaseResultCopy[locale].photos_published_cleanup_pending,
    media_unavailable: mediaReleaseResultCopy[locale].media_unavailable,
    media_scanner_unavailable: mediaReleaseResultCopy[locale].media_scanner_unavailable,
    media_malware_detected: mediaReleaseResultCopy[locale].media_malware_detected,
    media_missing: mediaReleaseResultCopy[locale].media_missing,
    media_invalid: mediaReleaseResultCopy[locale].media_invalid,
  };
  const cityName = cityResult.data
    ? locale === 'ar' ? cityResult.data.name_ar : locale === 'tr' ? cityResult.data.name_tr : cityResult.data.name_en
    : '';
  return (
    <main className="shell admin-venue-page" dir={locale === 'ar' ? 'rtl' : 'ltr'}>
      <Link className="admin-venue-back" href={`/${locale}/admin/venues`}>‹ {t.back}</Link>
      {query.created === '1' && <p className="admin-venue-feedback is-success" role="status">{t.created}</p>}
      {query.result && resultCopy[query.result] && <p className={`admin-venue-feedback${['saved', 'invited', 'archived', 'photos_published', 'photos_published_cleanup_pending'].includes(query.result) ? ' is-success' : ' is-error'}`} role={['saved', 'invited', 'archived', 'photos_published', 'photos_published_cleanup_pending'].includes(query.result) ? 'status' : 'alert'}>{resultCopy[query.result]}</p>}

      {venue.archived_at && <section className="admin-venue-panel"><p>{t.archived}</p></section>}
      {!venue.archived_at && <section className="admin-venue-editor-wrap">
        <AdminVenueEditor
          locale={locale}
          mode="edit"
          action={adminSaveVenueProfile}
          publicationStatus={venue.publication_status}
          cities={[{ id: venue.city_id, marketId: venue.market_id, name: cityName }]}
          venue={{
            id: venue.id,
            marketId: venue.market_id,
            cityId: venue.city_id,
            name: venue.display_name,
            area: venue.area ?? '',
            address: venue.address,
            latitude: venue.latitude === null ? null : Number(venue.latitude),
            longitude: venue.longitude === null ? null : Number(venue.longitude),
            description: venue.description ?? '',
            phone: venue.contact_phone ?? '',
            hourlyPriceMinor: Number(venue.hourly_price_minor),
            facilities: (facilityResult.data ?? []).map((row) => row.label),
            hours,
            photos,
          }}
        />
      </section>}

      {membershipResult.data && <section className="admin-venue-panel admin-venue-owner-panel"><h2>{t.owner}</h2><p>{ownerLabel}</p></section>}

      {storedPhotoPaths.length > 0 && !allCurrentPhotosReleased && <p className="admin-venue-private-note admin-venue-private-note-large"><span aria-hidden="true">ⓘ</span>{t.privatePhotos}</p>}
      {venue.publication_status === 'published' && storedPhotoPaths.length > 0 && !venue.archived_at && (
        <AdminVenueMediaRelease
          locale={locale}
          venueId={venue.id}
          photoCount={storedPhotoPaths.length}
          releasedCount={releasedPhotoCount}
          allCurrentPhotosReleased={allCurrentPhotosReleased}
          action={publishVenuePhotos}
        />
      )}
      {!membershipResult.data && !venue.archived_at && (
        <section className="admin-venue-panel admin-venue-owner-panel">
          <header className="admin-venue-panel-heading"><div><span className="admin-venue-step">06</span><div><h2>{t.assign}</h2><p>{t.noOwner}</p></div></div></header>
          <form className="admin-venue-owner-form" action={assignVenueOwner}>
            <input type="hidden" name="locale" value={locale} />
            <input type="hidden" name="venueId" value={venue.id} />
            <label><span>{t.email}</span><input type="email" name="email" autoComplete="email" required maxLength={254} /></label>
            <label><span>{t.reason}</span><textarea name="reason" minLength={1} maxLength={500} required rows={2} /></label>
            <button className="secondary-button" type="submit">{t.submit}</button>
          </form>
        </section>
      )}
      <div className="admin-venue-summary-cards">
        {[
          { title: t.photos, count: photoResult.data?.length ?? 0, failed: Boolean(photoResult.error) },
          { title: t.facilities, count: facilityResult.data?.length ?? 0, failed: Boolean(facilityResult.error) },
          { title: t.hours, count: hoursResult.data?.length ?? 0, failed: Boolean(hoursResult.error) },
        ].map((item) => <section className="admin-venue-count-card" key={item.title}><span>{item.title}</span><strong>{item.failed ? '—' : item.count}</strong></section>)}
      </div>
      <section className="admin-venue-panel admin-venue-subscription-panel"><h2>{t.subscription}</h2>{subscription ? <p>{new Intl.NumberFormat(locale,{style:'currency',currency:subscription.currency_code,maximumFractionDigits:subscription.currency_code==='TRY'?2:0}).format(subscription.currency_code==='TRY'?Number(subscription.monthly_price_minor)/100:Number(subscription.monthly_price_minor))} {t.monthly} · {subscriptionStatus}</p> : <p>{subscriptionResult.error ? t.unavailable : subscriptionStatus}</p>}</section>
    </main>
  );
}
