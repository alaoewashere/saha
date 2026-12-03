'use client';

type Locale = 'en' | 'tr' | 'ar';
type MediaReleaseAction = (form: FormData) => Promise<void>;

const copy = {
  en: {
    title: 'Release photos to the customer app',
    completeTitle: 'Current photos are live',
    body: 'The uploaded originals stay private. SAHA automatically checks the file type, size, and malware status of every photo before making any photo public. If the scan cannot run or finds a threat, nothing is published.',
    completeBody: 'All current field photos are published in the customer app.',
    count: (released: number, total: number) => `${released} of ${total} photos currently released`,
    reason: 'Release reason',
    reasonHint: 'For example: reviewed current field photos for the public listing.',
    submit: 'Publish photos',
  },
  tr: {
    title: 'Fotoğrafları müşteri uygulamasında yayınla',
    completeTitle: 'Güncel fotoğraflar yayında',
    body: 'Yüklenen orijinaller gizli kalır. SAHA, fotoğrafları herkese açmadan önce dosya türünü, boyutunu ve kötü amaçlı yazılım durumunu otomatik kontrol eder. Tarama çalışmazsa veya tehdit bulursa hiçbir fotoğraf yayınlanmaz.',
    completeBody: 'Sahanın güncel fotoğraflarının tümü müşteri uygulamasında yayında.',
    count: (released: number, total: number) => `${total} fotoğraftan ${released} tanesi yayınlandı`,
    reason: 'Yayınlama nedeni',
    reasonHint: 'Örnek: saha fotoğrafları herkese açık kayıt için incelendi.',
    submit: 'Fotoğrafları yayınla',
  },
  ar: {
    title: 'نشر الصور في تطبيق العملاء',
    completeTitle: 'الصور الحالية منشورة',
    body: 'تبقى النسخ الأصلية المرفوعة خاصة. يتحقق SAHA تلقائياً من نوع الملف وحجمه والبرمجيات الضارة في كل صورة قبل جعلها عامة. إذا تعذر الفحص أو اكتشف تهديداً فلن يتم نشر أي صورة.',
    completeBody: 'جميع صور الملعب الحالية منشورة في تطبيق العملاء.',
    count: (released: number, total: number) => `تم نشر ${released} من أصل ${total} صور`,
    reason: 'سبب النشر',
    reasonHint: 'مثال: تمت مراجعة صور الملعب الحالية للإدراج العام.',
    submit: 'نشر الصور',
  },
} as const;

export default function AdminVenueMediaRelease({
  locale,
  venueId,
  photoCount,
  releasedCount,
  allCurrentPhotosReleased,
  action,
}: {
  locale: Locale;
  venueId: string;
  photoCount: number;
  releasedCount: number;
  allCurrentPhotosReleased: boolean;
  action: MediaReleaseAction;
}) {
  const t = copy[locale];
  return (
    <section className="admin-venue-panel admin-venue-media-release" dir={locale === 'ar' ? 'rtl' : 'ltr'}>
      <h2>{allCurrentPhotosReleased ? t.completeTitle : t.title}</h2>
      <p>{allCurrentPhotosReleased ? t.completeBody : t.body}</p>
      <p className="admin-venue-media-release-count">{t.count(releasedCount, photoCount)}</p>
      {!allCurrentPhotosReleased && (
        <form action={action}>
          <input type="hidden" name="locale" value={locale} />
          <input type="hidden" name="venueId" value={venueId} />
          <label>
            <span>{t.reason}</span>
            <textarea name="reason" minLength={1} maxLength={500} required rows={2} placeholder={t.reasonHint} />
          </label>
          <button className="primary-button" type="submit">{t.submit}</button>
        </form>
      )}
    </section>
  );
}
