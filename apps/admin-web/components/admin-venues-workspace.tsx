'use client';

import {
  useEffect,
  useMemo,
  useRef,
  useState,
  type ReactNode,
  type TouchEvent,
} from 'react';
import Link from 'next/link';
import Image from 'next/image';
import { useRouter } from 'next/navigation';
import {
  archiveVenue,
  latestVenuePaymentVerification,
  publishVenue,
  recordVenuePaymentVerification,
  setVenuePublication,
} from '../app/[locale]/admin/(protected)/actions';

export type AdminVenueRecord = {
  id: string;
  name: string;
  marketId: string;
  cityId: string;
  cityName: string;
  address: string;
  area: string;
  hourlyPriceMinor: number;
  currencyCode: string;
  publicationStatus: string;
  archivedAt: string | null;
  subscriptionMonthlyMinor: number | null;
  subscriptionStatus: string;
  createdAt: string;
  ownerName: string;
  ownerAssigned: boolean;
  photos: { url: string; caption: string | null }[];
};

type Metrics = {
  total: number;
  draft: number;
  pending: number;
  published: number;
  suspended: number;
  archived: number;
};
type VenueStatus =
  'all' | 'draft' | 'pending_review' | 'published' | 'suspended' | 'archived';
type VerificationErrorKey =
  | 'paymentDetailsNotReady'
  | 'verificationUnavailable'
  | 'verificationDenied'
  | 'verificationInvalid'
  | 'verificationAccountData'
  | 'verificationNotFound'
  | 'verificationStale'
  | 'verificationDetailsChanged';

type PaymentVerificationDetails = {
  accountHolderName: string;
  bankName: string;
  iban: string;
  updatedAt: string;
  ownerVerified: boolean;
};

const copy = {
  en: {
    title: 'Venues',
    subtitle: 'Manage football fields, owners, and publication across SAHA.',
    add: 'Add Venue',
    refresh: 'Refresh',
    total: 'Total venues',
    draft: 'Draft',
    pending: 'Pending review',
    published: 'Published',
    suspended: 'Unpublished',
    archived: 'Archived',
    search: 'Search venues',
    searchHint: 'Venue, owner, address or area',
    market: 'Market',
    city: 'City',
    status: 'Publication',
    sort: 'Sort',
    newest: 'Newest first',
    oldest: 'Oldest first',
    all: 'All',
    iraq: 'Iraq',
    turkey: 'Türkiye',
    clear: 'Clear filters',
    matching: 'matching venues',
    details: 'View details',
    publication: 'Manage publication',
    inApp: 'Visible in customer app',
    notInApp: 'Not in customer app',
    hourly: 'Hourly price',
    owner: 'Field owner',
    submitted: 'Added',
    noOwner: 'No owner assigned',
    ownerUnavailable: 'Owner identity unavailable',
    noPhotos: 'Venue photo unavailable',
    photos: 'photos',
    photo: 'Venue photo',
    previousPhoto: 'Previous photo',
    nextPhoto: 'Next photo',
    close: 'Close gallery',
    noResults: 'No venues match these filters.',
    empty: 'No venues have been created yet.',
    error:
      'Venue information could not be loaded. Check the admin session and database connection.',
    modalTitle: 'Manage publication',
    current: 'Current status',
    requested: 'Set status to',
    reason: 'Reason (required)',
    reasonHint: 'Add a short reason for the audited status change.',
    save: 'Save status',
    cancel: 'Cancel',
    publishingNotice:
      'SAHA validates and scans every current photo, then publishes the field and photos together. If a photo fails its checks or photo storage is unavailable, neither is published. Check the owner’s payment details below and record how you verified them. First publication starts the field’s one-time free month.',
    publishAction: 'Publish in customer app',
    publishDisabledHint: 'Record a payment check first. If the owner phone is still unverified, a Super Admin can use the audited manual check for this field.',
    publishing: 'Scanning photos and publishing…',
    publishSuccess: 'The venue and its photos are published and visible in customer app discovery.',
    publishCleanupPending: 'The venue and photos are live, but an older public photo copy could not be removed.',
    publishInvalid: 'Click “I checked it — save” above and wait for “Payment check saved.” Then enter a reason and confirm the first-month terms before publishing.',
    publishScannerUnavailable: 'Automatic photo scanning is unavailable. Nothing was published; try again when the scanner is available.',
    publishMalwareDetected: 'A venue photo was blocked by the automatic security scan. Nothing was published.',
    publishPhotoInvalid: 'A venue photo failed its file checks. Nothing was published.',
    publishMediaUnavailable: 'Photo storage could not finish publishing. The venue and photos were not published; try again later.',
    publishMediaCleanupPending: 'The venue was not published, but Storage could not confirm removal of every prepared photo. Contact support before retrying.',
    publishOwner: 'Assign a verified owner before publishing this venue.',
    publishDetails: 'Complete the venue name, area, address, map pin, phone, and hourly price first.',
    publishHours: 'Add opening hours for all seven days before publishing.',
    publishPhotos: 'Add between one and ten venue photos before publishing.',
    publishDuplicate: 'A similar venue name or address already exists in this city. Review it before publishing.',
    publishSubscription: 'The field subscription is missing or its trial/term is not eligible for publication.',
    publishMarket: 'This venue’s market or city is disabled.',
    publishAlready: 'This venue is already published.',
    publishArchived: 'Archived venues cannot be published.',
    publishBlocked: 'This venue is not in a publishable state.',
    publishNotFound: 'Venue not found. Refresh the page and try again.',
    publishUnavailable: 'The publish database update is not installed on this project yet.',
    publishError: 'Venue could not be published. Check your access and the venue details.',
    publishPaymentVerificationMissing: 'Record a payment destination check for this venue before publishing.',
    publishPaymentVerificationStale: 'The owner’s payment details changed after verification. Check them again and create a new record.',
    verificationMethod: 'How did you check it? Add a short reason.',
    verificationMethodHint: 'One short sentence is enough. Example: Matched the name and account in the bank app. Do not enter account numbers.',
    verificationMethodPlaceholder: 'Example: Matched the account with the owner’s bank app',
    paymentDetailsTitle: 'Current owner payment details',
    paymentDetailsUnavailable: 'No payment details were included with this venue application.',
    paymentOwnerVerificationPending: 'The owner phone is not verified. SMS/OTP is disabled for now. A Super Admin may record a manual payment check for this field; this does not verify the phone.',
    manualVerificationConsent: 'I independently checked these payment details using a trusted source. I understand this records a manual exception for this field only and does not verify the owner’s phone.',
    paymentOwnerPhoneRemainsUnverified: 'Manual payment check saved for this field. The owner’s phone remains unverified.',
    paymentAccountHolder: 'Account holder',
    paymentBank: 'Bank',
    paymentIban: 'IBAN',
    paymentCheckSaved: 'Payment check saved. SAHA keeps its record ID automatically.',
    recordVerification: 'I checked it — save',
    recordingVerification: 'Recording check…',
    verificationAccountData: 'Do not include IBANs, account numbers, phone numbers or other payment details in these notes.',
    paymentDetailsNotReady: 'The payment details could not be checked. Refresh the field details and try again.',
    verificationUnavailable: 'The verification log is not available yet. Apply the reviewed Development migration first.',
    verificationDenied: 'Your Super Admin session could not record this check. Sign in again and retry.',
    verificationInvalid: 'Briefly describe how you checked the payment details.',
    verificationNotFound: 'This venue could not be found. Refresh and try again.',
    verificationStale: 'The payment details changed. Check the current details and create a new verification record.',
    verificationDetailsChanged: 'The owner changed these details while you were reviewing them. Reload and verify the current details again.',
    confirmTrial: 'I understand publishing makes this venue visible. Its one-time free first month starts on first publication and is never reset by republication.',
    publishReasonHint: 'Example: New venue approved after the owner and listing checks.',
    actionDraft: 'Move to draft',
    actionSuspended: 'Suspend venue',
    saved: 'Publication status updated.',
    failed:
      'The status change could not be saved. Check the venue state and authorization.',
    statusUnchanged: 'This venue is already in that status. Choose a different status to save a change.',
    statusDenied: 'Your Super Admin session is not authorized to change this venue status. Sign in again and retry.',
    statusArchived: 'This venue is archived and its status cannot be changed.',
    statusNotFound: 'This venue no longer exists. Refresh the page and try again.',
    statusUnavailable: 'The venue status update is unavailable because its database function is not installed.',
    archiveAction: 'Delete venue',
    archiveTitle: 'Delete this venue?',
    archiveHint: 'This removes the venue from the customer app and active lists. Booking, payment, subscription, and audit history stay available. The owner can submit another venue after deletion.',
    archiveReasonHint: 'Why is this venue being deleted?',
    archiveConfirm: 'Delete venue',
    archivedFeedback: 'Venue deleted and archived. Its history is retained.',
    archiveFailed: 'The venue could not be archived. Check its status and your access.',
    subscription: 'Subscription',
    subscriptionMissing: 'Subscription record missing',
    monthly: 'per month',
    subscriptionStates: { pending_activation: 'Pending activation', scheduled: 'Scheduled', trial_active: 'Trial active', active_paid: 'Active', grace: 'Payment grace period', expired_restricted: 'Restricted', archived: 'Archived' } as Record<string,string>,
    invalid: 'Please enter a reason before saving.',
    statuses: {
      draft: 'Draft',
      pending_review: 'Pending review',
      published: 'Published',
      suspended: 'Unpublished',
      archived: 'Archived',
    } as Record<string, string>,
  },
  tr: {
    title: 'Sahalar',
    subtitle:
      'SAHA genelinde futbol sahalarını, işletmecileri ve yayın durumunu yönetin.',
    add: 'Saha ekle',
    refresh: 'Yenile',
    total: 'Toplam saha',
    draft: 'Taslak',
    pending: 'İnceleme bekliyor',
    published: 'Yayında',
    suspended: 'Yayında değil',
    archived: 'Arşivlendi',
    search: 'Sahalarda ara',
    searchHint: 'Saha, işletmeci, adres veya bölge',
    market: 'Pazar',
    city: 'Şehir',
    status: 'Yayın',
    sort: 'Sırala',
    newest: 'En yeni',
    oldest: 'En eski',
    all: 'Tümü',
    iraq: 'Irak',
    turkey: 'Türkiye',
    clear: 'Filtreleri temizle',
    matching: 'eşleşen saha',
    details: 'Ayrıntıları gör',
    publication: 'Yayını yönet',
    inApp: 'Müşteri uygulamasında yayında',
    notInApp: 'Müşteri uygulamasında değil',
    hourly: 'Saatlik fiyat',
    owner: 'Saha işletmecisi',
    submitted: 'Eklenme',
    noOwner: 'İşletmeci atanmamış',
    ownerUnavailable: 'İşletmeci kimliği kullanılamıyor',
    noPhotos: 'Saha fotoğrafı yok',
    photos: 'fotoğraf',
    photo: 'Saha fotoğrafı',
    previousPhoto: 'Önceki fotoğraf',
    nextPhoto: 'Sonraki fotoğraf',
    close: 'Galeriyi kapat',
    noResults: 'Bu filtrelerle eşleşen saha yok.',
    empty: 'Henüz saha oluşturulmadı.',
    error:
      'Saha bilgileri yüklenemedi. Yönetici oturumunu ve veritabanı bağlantısını kontrol edin.',
    modalTitle: 'Yayın durumunu yönet',
    current: 'Mevcut durum',
    requested: 'Yeni durum',
    reason: 'Gerekçe (zorunlu)',
    reasonHint: 'Denetlenen durum değişikliği için kısa bir gerekçe yazın.',
    save: 'Durumu kaydet',
    cancel: 'Vazgeç',
    publishingNotice:
      'SAHA mevcut tüm fotoğrafları doğrular ve tarar, ardından sahayı ve fotoğrafları birlikte yayınlar. Bir fotoğraf kontrolleri geçemezse veya fotoğraf depolama kullanılamazsa ikisi de yayınlanmaz. Aşağıdaki işletmeci ödeme bilgilerini kontrol edip nasıl doğruladığınızı kaydedin. İlk yayın, sahanın tek seferlik ücretsiz ayını başlatır.',
    publishAction: 'Müşteri uygulamasında yayınla',
    publishDisabledHint: 'Önce ödeme kontrolünü kaydedin. İşletmeci telefonu doğrulanmamışsa Super Admin bu saha için denetlenen manuel kontrolü kullanabilir.',
    publishing: 'Fotoğraflar taranıyor ve yayınlanıyor…',
    publishSuccess: 'Saha ve fotoğrafları yayınlandı; müşteri uygulamasında görünür.',
    publishCleanupPending: 'Saha ve fotoğraflar yayında ancak eski bir herkese açık fotoğraf kopyası silinemedi.',
    publishInvalid: 'Önce yukarıdaki “Kontrol ettim — kaydet” düğmesine basın ve “Ödeme kontrolü kaydedildi” mesajını bekleyin. Ardından gerekçe girip ilk ay koşullarını onaylayın.',
    publishScannerUnavailable: 'Otomatik fotoğraf taraması kullanılamıyor. Hiçbir şey yayınlanmadı; tarayıcı kullanılabilir olduğunda tekrar deneyin.',
    publishMalwareDetected: 'Bir saha fotoğrafı otomatik güvenlik taramasında engellendi. Hiçbir şey yayınlanmadı.',
    publishPhotoInvalid: 'Bir saha fotoğrafı dosya kontrollerini geçemedi. Hiçbir şey yayınlanmadı.',
    publishMediaUnavailable: 'Fotoğraf depolama işlemi tamamlanamadı. Saha ve fotoğraflar yayınlanmadı; daha sonra tekrar deneyin.',
    publishMediaCleanupPending: 'Saha yayınlanmadı ancak Storage hazırlanan fotoğrafların tümünü kaldırdığını doğrulayamadı. Yeniden denemeden önce destek ekibiyle iletişime geçin.',
    publishOwner: 'Yayınlamadan önce doğrulanmış bir işletmeci atayın.',
    publishDetails: 'Önce saha adını, bölgeyi, adresi, harita konumunu, telefonu ve saatlik ücreti tamamlayın.',
    publishHours: 'Yayınlamadan önce yedi günün çalışma saatlerini ekleyin.',
    publishPhotos: 'Yayınlamadan önce bir ile on arasında saha fotoğrafı ekleyin.',
    publishDuplicate: 'Bu şehirde benzer bir saha adı veya adresi var. Yayınlamadan önce inceleyin.',
    publishSubscription: 'Saha aboneliği yok veya deneme/dönem yayınlamaya uygun değil.',
    publishMarket: 'Bu sahanın pazarı veya şehri devre dışı.',
    publishAlready: 'Bu saha zaten yayında.',
    publishArchived: 'Arşivlenen sahalar yayınlanamaz.',
    publishBlocked: 'Bu saha yayınlanabilir durumda değil.',
    publishNotFound: 'Saha bulunamadı. Sayfayı yenileyip tekrar deneyin.',
    publishUnavailable: 'Yayınlama veritabanı güncellemesi henüz bu projeye kurulmadı.',
    publishError: 'Saha yayınlanamadı. Erişiminizi ve saha bilgilerini kontrol edin.',
    publishPaymentVerificationMissing: 'Yayınlamadan önce bu saha için ödeme hesabı kontrolü kaydedin.',
    publishPaymentVerificationStale: 'İşletmecinin ödeme bilgileri doğrulamadan sonra değişti. Yeniden kontrol edip yeni kayıt oluşturun.',
    verificationMethod: 'Nasıl kontrol ettiniz? Kısa bir gerekçe ekleyin.',
    verificationMethodHint: 'Tek kısa cümle yeterli. Örnek: İsim ve hesabı banka uygulamasından karşılaştırdım. Hesap numarası yazmayın.',
    verificationMethodPlaceholder: 'Örnek: Hesabı işletmecinin banka uygulamasından karşılaştırdım',
    paymentDetailsTitle: 'İşletmecinin mevcut ödeme bilgileri',
    paymentDetailsUnavailable: 'Bu saha başvurusunda ödeme bilgisi bulunmuyor.',
    paymentOwnerVerificationPending: 'İşletmecinin telefonu doğrulanmadı. SMS/OTP şimdilik devre dışı. Super Admin bu saha için manuel ödeme kontrolü kaydedebilir; bu işlem telefonu doğrulamaz.',
    manualVerificationConsent: 'Bu ödeme bilgilerini güvenilir bir kaynaktan bağımsız olarak kontrol ettim. Bu işlemin yalnızca bu saha için manuel istisna kaydettiğini ve işletmecinin telefonunu doğrulamadığını anlıyorum.',
    paymentOwnerPhoneRemainsUnverified: 'Bu saha için manuel ödeme kontrolü kaydedildi. İşletmecinin telefonu doğrulanmamış durumda.',
    paymentAccountHolder: 'Hesap sahibi',
    paymentBank: 'Banka',
    paymentIban: 'IBAN',
    paymentCheckSaved: 'Ödeme kontrolü kaydedildi. Kayıt kimliğini SAHA otomatik saklar.',
    recordVerification: 'Kontrol ettim — kaydet',
    recordingVerification: 'Kontrol kaydediliyor…',
    verificationAccountData: 'Bu notlara IBAN, hesap numarası, telefon numarası veya başka ödeme bilgisi yazmayın.',
    paymentDetailsNotReady: 'Ödeme bilgileri kontrol edilemedi. Saha bilgilerini yenileyip tekrar deneyin.',
    verificationUnavailable: 'Doğrulama kaydı henüz kullanılamıyor. Önce incelenen Development migration’ını uygulayın.',
    verificationDenied: 'Super Admin oturumunuz bu kontrolü kaydedemedi. Yeniden giriş yapıp deneyin.',
    verificationInvalid: 'Ödeme bilgilerini nasıl kontrol ettiğinizi kısaca yazın.',
    verificationNotFound: 'Saha bulunamadı. Sayfayı yenileyip tekrar deneyin.',
    verificationStale: 'Ödeme bilgileri değişti. Güncel bilgileri kontrol edip yeni doğrulama kaydı oluşturun.',
    verificationDetailsChanged: 'Siz incelerken işletmeci bu bilgileri değiştirdi. Sayfayı yenileyip güncel bilgileri tekrar doğrulayın.',
    confirmTrial: 'Yayınlamanın sahayı görünür yapacağını anlıyorum. Tek seferlik ücretsiz ilk ay ilk yayında başlar ve yeniden yayınlamayla sıfırlanmaz.',
    publishReasonHint: 'Örnek: İşletmeci ve saha kontrollerinden sonra yeni saha onaylandı.',
    actionDraft: 'Taslağa al',
    actionSuspended: 'Sahayı yayından kaldır',
    saved: 'Yayın durumu güncellendi.',
    failed:
      'Durum değişikliği kaydedilemedi. Saha durumunu ve yetkiyi kontrol edin.',
    statusUnchanged: 'Saha zaten bu durumda. Değişikliği kaydetmek için farklı bir durum seçin.',
    statusDenied: 'Super Admin oturumunuz bu saha durumunu değiştiremez. Yeniden giriş yapıp deneyin.',
    statusArchived: 'Bu saha arşivlenmiş ve durumu değiştirilemez.',
    statusNotFound: 'Bu saha artık mevcut değil. Sayfayı yenileyip tekrar deneyin.',
    statusUnavailable: 'Saha durumu güncellemesi kullanılamıyor; gerekli veritabanı işlevi kurulu değil.',
    archiveAction: 'Sahayı sil',
    archiveTitle: 'Bu saha silinsin mi?',
    archiveHint: 'Saha müşteri uygulamasından ve etkin listelerden kaldırılır. Rezervasyon, ödeme, abonelik ve denetim geçmişi korunur. İşletmeci silme işleminden sonra yeni bir saha için başvurabilir.',
    archiveReasonHint: 'Bu saha neden siliniyor?',
    archiveConfirm: 'Sahayı sil',
    archivedFeedback: 'Saha silindi ve arşivlendi. Geçmiş kayıtları korunuyor.',
    archiveFailed: 'Saha arşivlenemedi. Durumunu ve erişiminizi kontrol edin.',
    subscription: 'Abonelik',
    subscriptionMissing: 'Abonelik kaydı bulunamadı',
    monthly: 'aylık',
    subscriptionStates: { pending_activation: 'Etkinleştirme bekliyor', scheduled: 'Planlandı', trial_active: 'Deneme etkin', active_paid: 'Etkin', grace: 'Ödeme ek süresi', expired_restricted: 'Kısıtlandı', archived: 'Arşivlendi' } as Record<string,string>,
    invalid: 'Kaydetmeden önce bir gerekçe yazın.',
    statuses: {
      draft: 'Taslak',
      pending_review: 'İnceleme bekliyor',
      published: 'Yayında',
      suspended: 'Yayında değil',
      archived: 'Arşivlendi',
    } as Record<string, string>,
  },
  ar: {
    title: 'الملاعب',
    subtitle: 'إدارة ملاعب كرة القدم والمالكين والنشر عبر SAHA.',
    add: 'إضافة ملعب',
    refresh: 'تحديث',
    total: 'إجمالي الملاعب',
    draft: 'مسودة',
    pending: 'بانتظار المراجعة',
    published: 'منشور',
    suspended: 'غير منشور',
    archived: 'مؤرشف',
    search: 'ابحث في الملاعب',
    searchHint: 'الملعب أو المالك أو العنوان أو المنطقة',
    market: 'السوق',
    city: 'المدينة',
    status: 'النشر',
    sort: 'الترتيب',
    newest: 'الأحدث أولاً',
    oldest: 'الأقدم أولاً',
    all: 'الكل',
    iraq: 'العراق',
    turkey: 'تركيا',
    clear: 'مسح المرشحات',
    matching: 'ملعب مطابق',
    details: 'عرض التفاصيل',
    publication: 'إدارة النشر',
    inApp: 'ظاهر في تطبيق العملاء',
    notInApp: 'غير ظاهر في تطبيق العملاء',
    hourly: 'السعر للساعة',
    owner: 'مالك الملعب',
    submitted: 'تاريخ الإضافة',
    noOwner: 'لم يُعيّن مالك',
    ownerUnavailable: 'هوية المالك غير متاحة',
    noPhotos: 'صورة الملعب غير متاحة',
    photos: 'صور',
    photo: 'صورة الملعب',
    previousPhoto: 'الصورة السابقة',
    nextPhoto: 'الصورة التالية',
    close: 'إغلاق المعرض',
    noResults: 'لا توجد ملاعب تطابق هذه المرشحات.',
    empty: 'لم تتم إضافة ملاعب بعد.',
    error:
      'تعذر تحميل معلومات الملاعب. تحقق من جلسة المسؤول والاتصال بقاعدة البيانات.',
    modalTitle: 'إدارة النشر',
    current: 'الحالة الحالية',
    requested: 'الحالة المطلوبة',
    reason: 'السبب (مطلوب)',
    reasonHint: 'أضف سبباً موجزاً لتغيير الحالة المسجل.',
    save: 'حفظ الحالة',
    cancel: 'إلغاء',
    publishingNotice:
      'يتحقق SAHA من جميع الصور الحالية ويفحصها، ثم ينشر الملعب وصوره معاً. إذا لم تجتز صورة الفحوص أو تعذر تخزين الصور فلن يُنشر أي منهما. تحقق من بيانات دفع المالك أدناه وسجّل طريقة التحقق. يبدأ النشر الأول الشهر المجاني الوحيد للملعب.',
    publishAction: 'انشر في تطبيق العملاء',
    publishDisabledHint: 'سجّل فحص الدفع أولاً. إذا لم يكن هاتف المالك موثقاً، يمكن للمشرف العام إجراء فحص يدوي مدقق لهذا الملعب.',
    publishing: 'جارٍ فحص الصور والنشر…',
    publishSuccess: 'تم نشر الملعب وصوره وأصبح ظاهراً في تطبيق العملاء.',
    publishCleanupPending: 'الملعب وصوره منشورة، لكن تعذر حذف نسخة عامة قديمة من إحدى الصور.',
    publishInvalid: 'اضغط أولاً على «تحققت — حفظ» أعلاه وانتظر رسالة «تم حفظ التحقق من الدفع». ثم اكتب السبب وأكّد شروط الشهر الأول قبل النشر.',
    publishScannerUnavailable: 'الفحص التلقائي للصور غير متاح. لم يتم نشر أي شيء؛ حاول مجدداً عند توفر الفاحص.',
    publishMalwareDetected: 'تم حظر صورة للملعب بواسطة فحص الأمان التلقائي. لم يتم نشر أي شيء.',
    publishPhotoInvalid: 'لم تجتز إحدى صور الملعب فحوص الملف. لم يتم نشر أي شيء.',
    publishMediaUnavailable: 'تعذر إكمال تخزين الصور. لم يُنشر الملعب أو صوره؛ حاول مرة أخرى لاحقاً.',
    publishMediaCleanupPending: 'لم يُنشر الملعب، لكن تعذر على Storage تأكيد إزالة كل الصور المُجهزة. تواصل مع الدعم قبل إعادة المحاولة.',
    publishOwner: 'عيّن مالكاً موثقاً قبل نشر الملعب.',
    publishDetails: 'أكمل اسم الملعب والمنطقة والعنوان وموقع الخريطة والهاتف والسعر بالساعة أولاً.',
    publishHours: 'أضف ساعات العمل للأيام السبعة قبل النشر.',
    publishPhotos: 'أضف من صورة واحدة إلى عشر صور للملعب قبل النشر.',
    publishDuplicate: 'يوجد اسم ملعب أو عنوان مشابه في هذه المدينة. راجعه قبل النشر.',
    publishSubscription: 'اشتراك الملعب غير موجود أو أن التجربة/المدة غير مؤهلة للنشر.',
    publishMarket: 'سوق هذا الملعب أو مدينته معطل.',
    publishAlready: 'هذا الملعب منشور بالفعل.',
    publishArchived: 'لا يمكن نشر الملاعب المؤرشفة.',
    publishBlocked: 'حالة هذا الملعب لا تسمح بنشره.',
    publishNotFound: 'لم يتم العثور على الملعب. حدّث الصفحة وحاول مرة أخرى.',
    publishUnavailable: 'لم يتم تثبيت تحديث قاعدة بيانات النشر في هذا المشروع بعد.',
    publishError: 'تعذر نشر الملعب. تحقق من صلاحيتك وتفاصيل الملعب.',
    publishPaymentVerificationMissing: 'سجل فحص وجهة الدفع لهذا الملعب قبل النشر.',
    publishPaymentVerificationStale: 'تغيرت بيانات دفع المالك بعد التحقق. افحصها مجدداً وأنشئ سجلاً جديداً.',
    verificationMethod: 'كيف تحققت منها؟ أضف سبباً مختصراً.',
    verificationMethodHint: 'جملة قصيرة واحدة تكفي. مثال: طابقت الاسم والحساب في تطبيق البنك. لا تكتب رقم الحساب.',
    verificationMethodPlaceholder: 'مثال: طابقت الحساب مع تطبيق البنك الخاص بالمالك',
    paymentDetailsTitle: 'بيانات الدفع الحالية للمالك',
    paymentDetailsUnavailable: 'لا توجد بيانات دفع ضمن طلب هذا الملعب.',
    paymentOwnerVerificationPending: 'هاتف المالك غير موثق. تم تعطيل SMS/OTP مؤقتاً. يمكن للمشرف العام تسجيل فحص دفع يدوي لهذا الملعب؛ وهذا لا يوثق الهاتف.',
    manualVerificationConsent: 'تحققت من بيانات الدفع بشكل مستقل باستخدام مصدر موثوق. أفهم أن هذا يسجل استثناءً يخص هذا الملعب فقط ولا يوثق هاتف المالك.',
    paymentOwnerPhoneRemainsUnverified: 'تم حفظ فحص الدفع اليدوي لهذا الملعب. يظل هاتف المالك غير موثق.',
    paymentAccountHolder: 'صاحب الحساب',
    paymentBank: 'البنك',
    paymentIban: 'IBAN',
    paymentCheckSaved: 'تم حفظ التحقق من الدفع. تحتفظ SAHA بمعرّف السجل تلقائياً.',
    recordVerification: 'تحققت منها — احفظ',
    recordingVerification: 'جارٍ تسجيل الفحص…',
    verificationAccountData: 'لا تكتب IBAN أو رقم حساب أو هاتف أو أي بيانات دفع أخرى في هذه الملاحظات.',
    paymentDetailsNotReady: 'تعذر فحص بيانات الدفع. حدّث بيانات الملعب وحاول مجدداً.',
    verificationUnavailable: 'سجل التحقق غير متاح بعد. طبّق migration Development بعد مراجعتها أولاً.',
    verificationDenied: 'تعذر على جلسة Super Admin تسجيل الفحص. سجّل الدخول مجدداً وحاول.',
    verificationInvalid: 'اكتب بإيجاز كيف تحققت من بيانات الدفع.',
    verificationNotFound: 'تعذر العثور على الملعب. حدّث الصفحة وحاول مجدداً.',
    verificationStale: 'تغيرت بيانات الدفع. افحص البيانات الحالية وأنشئ سجل تحقق جديداً.',
    verificationDetailsChanged: 'غيّر المالك هذه البيانات أثناء مراجعتك لها. حدّث الصفحة وتحقق من البيانات الحالية مجدداً.',
    confirmTrial: 'أفهم أن النشر سيُظهر الملعب. يبدأ الشهر المجاني الأول لمرة واحدة عند أول نشر ولا يعاد عند إعادة النشر.',
    publishReasonHint: 'مثال: تمت الموافقة على الملعب بعد التحقق من المالك والبيانات.',
    actionDraft: 'نقل إلى المسودة',
    actionSuspended: 'إيقاف نشر الملعب',
    saved: 'تم تحديث حالة النشر.',
    failed: 'تعذر حفظ تغيير الحالة. تحقق من حالة الملعب والصلاحية.',
    statusUnchanged: 'الملعب في هذه الحالة بالفعل. اختر حالة مختلفة لحفظ التغيير.',
    statusDenied: 'جلسة Super Admin غير مخولة لتغيير حالة هذا الملعب. سجّل الدخول مجدداً وحاول.',
    statusArchived: 'هذا الملعب مؤرشف ولا يمكن تغيير حالته.',
    statusNotFound: 'لم يعد هذا الملعب موجوداً. حدّث الصفحة وحاول مجدداً.',
    statusUnavailable: 'تحديث حالة الملعب غير متاح لأن وظيفة قاعدة البيانات المطلوبة غير مثبّتة.',
    archiveAction: 'حذف الملعب',
    archiveTitle: 'هل تريد حذف هذا الملعب؟',
    archiveHint: 'سيُزال الملعب من تطبيق العملاء والقوائم النشطة. ستبقى سجلات الحجوزات والمدفوعات والاشتراك والتدقيق محفوظة. يمكن للمالك إرسال طلب لملعب جديد بعد الحذف.',
    archiveReasonHint: 'ما سبب حذف هذا الملعب؟',
    archiveConfirm: 'حذف الملعب',
    archivedFeedback: 'تم حذف الملعب وأرشفته مع الاحتفاظ بسجلاته.',
    archiveFailed: 'تعذرت أرشفة الملعب. تحقق من حالته وصلاحياتك.',
    subscription: 'الاشتراك',
    subscriptionMissing: 'سجل الاشتراك غير موجود',
    monthly: 'شهريًا',
    subscriptionStates: { pending_activation: 'بانتظار التفعيل', scheduled: 'مجدول', trial_active: 'التجربة نشطة', active_paid: 'نشط', grace: 'فترة سماح للدفع', expired_restricted: 'مقيّد', archived: 'مؤرشف' } as Record<string,string>,
    invalid: 'أدخل السبب قبل الحفظ.',
    statuses: {
      draft: 'مسودة',
      pending_review: 'بانتظار المراجعة',
      published: 'منشور',
      suspended: 'غير منشور',
      archived: 'مؤرشف',
    } as Record<string, string>,
  },
} as const;

function Icon({
  name,
}: {
  name:
    | 'field'
    | 'clock'
    | 'check'
    | 'pause'
    | 'search'
    | 'pin'
    | 'money'
    | 'close'
    | 'left'
    | 'right';
}) {
  const paths: Record<typeof name, ReactNode> = {
    field: (
      <>
        <rect x="3" y="4" width="18" height="16" rx="2" />
        <path d="M12 4v16M3 12h3m12 0h3M12 8a4 4 0 0 1 0 8" />
      </>
    ),
    clock: (
      <>
        <circle cx="12" cy="12" r="9" />
        <path d="M12 7v5l3 2" />
      </>
    ),
    check: (
      <>
        <circle cx="12" cy="12" r="9" />
        <path d="m8 12 2.5 2.5L16 9" />
      </>
    ),
    pause: (
      <>
        <circle cx="12" cy="12" r="9" />
        <path d="M10 8v8m4-8v8" />
      </>
    ),
    search: (
      <>
        <circle cx="10.8" cy="10.8" r="6.8" />
        <path d="m16 16 5 5" />
      </>
    ),
    pin: (
      <>
        <path d="M20 10c0 5-8 12-8 12S4 15 4 10a8 8 0 1 1 16 0Z" />
        <circle cx="12" cy="10" r="2.5" />
      </>
    ),
    money: (
      <>
        <rect x="3" y="5" width="18" height="14" rx="2" />
        <path d="M7 12h10m-5-4v8" />
      </>
    ),
    close: <path d="m6 6 12 12M18 6 6 18" />,
    left: <path d="m15 18-6-6 6-6" />,
    right: <path d="m9 18 6-6-6-6" />,
  };
  return (
    <svg
      aria-hidden="true"
      viewBox="0 0 24 24"
      fill="none"
      stroke="currentColor"
      strokeWidth="1.8"
      strokeLinecap="round"
      strokeLinejoin="round"
    >
      {paths[name]}
    </svg>
  );
}

function VenuePhotos({
  venue,
  onOpen,
  labels,
}: {
  venue: AdminVenueRecord;
  onOpen: (index: number) => void;
  labels: {
    photo: string;
    previousPhoto: string;
    nextPhoto: string;
    noPhotos: string;
    photos: string;
  };
}) {
  const [index, setIndex] = useState(0);
  const [failed, setFailed] = useState(false);
  const startX = useRef<number | null>(null);
  const photos = venue.photos;
  const step = (direction: number) =>
    setIndex(
      (current) => (current + direction + photos.length) % photos.length,
    );
  const onTouchEnd = (event: TouchEvent) => {
    if (startX.current === null) return;
    const delta = event.changedTouches[0]?.clientX - startX.current;
    if (typeof delta === 'number' && Math.abs(delta) > 36 && photos.length > 1)
      step(delta > 0 ? -1 : 1);
    startX.current = null;
  };
  return (
    <div
      className={`admin-venue-media${photos.length && !failed ? '' : ' is-empty'}`}
      onTouchStart={(event) => {
        startX.current = event.touches[0]?.clientX ?? null;
      }}
      onTouchEnd={onTouchEnd}
    >
      {photos.length && !failed ? (
        <button
          type="button"
          className="admin-venue-photo-open"
          onClick={() => onOpen(index)}
          aria-label={`${labels.photo} ${index + 1}`}
        >
          {/* Venue photos are administrator-visible HTTPS URLs from venue_photos, not private evidence. */}
          <Image
            src={photos[index]?.url ?? ''}
            alt={photos[index]?.caption || venue.name}
            width={800}
            height={450}
            unoptimized
            onError={() => setFailed(true)}
          />
        </button>
      ) : (
        <div
          className="admin-venue-photo-placeholder"
          role="img"
          aria-label={labels.noPhotos}
        >
          <Icon name="field" />
        </div>
      )}
      {photos.length > 1 && !failed && (
        <>
          <button
            type="button"
            className="admin-venue-photo-nav is-prev"
            onClick={(event) => {
              event.stopPropagation();
              step(-1);
            }}
            aria-label={labels.previousPhoto}
          >
            <Icon name="left" />
          </button>
          <button
            type="button"
            className="admin-venue-photo-nav is-next"
            onClick={(event) => {
              event.stopPropagation();
              step(1);
            }}
            aria-label={labels.nextPhoto}
          >
            <Icon name="right" />
          </button>
          <span className="admin-venue-photo-count" aria-live="polite">
            {index + 1} / {photos.length}
          </span>
          <span className="admin-venue-photo-dots" aria-hidden="true">
            {photos.map((photo, i) => (
              <i
                key={`${photo.url}-${i}`}
                className={i === index ? 'is-active' : ''}
              />
            ))}
          </span>
        </>
      )}
      {photos.length > 0 && (
        <span className="admin-venue-photo-total">
          {photos.length} {labels.photos}
        </span>
      )}
    </div>
  );
}

export default function AdminVenuesWorkspace({
  locale,
  venues,
  metrics,
  failed,
  result,
}: {
  locale: 'en' | 'tr' | 'ar';
  venues: AdminVenueRecord[];
  metrics: Metrics;
  failed: boolean;
  result: string;
}) {
  const t = copy[locale];
  const publicationFeedbackByResult: Record<string, { message: string; success: boolean }> = {
    published: { message: t.publishSuccess, success: true },
    publish_invalid: { message: t.publishInvalid, success: false },
    publish_owner: { message: t.publishOwner, success: false },
    publish_details: { message: t.publishDetails, success: false },
    publish_hours: { message: t.publishHours, success: false },
    publish_photos: { message: t.publishPhotos, success: false },
    publish_duplicate: { message: t.publishDuplicate, success: false },
    publish_subscription: { message: t.publishSubscription, success: false },
    publish_market: { message: t.publishMarket, success: false },
    publish_already: { message: t.publishAlready, success: false },
    publish_archived: { message: t.publishArchived, success: false },
    publish_blocked: { message: t.publishBlocked, success: false },
    publish_not_found: { message: t.publishNotFound, success: false },
    publish_payment_verification_missing: { message: t.publishPaymentVerificationMissing, success: false },
    publish_payment_verification_stale: { message: t.publishPaymentVerificationStale, success: false },
    publish_scanner_unavailable: { message: t.publishScannerUnavailable, success: false },
    publish_malware_detected: { message: t.publishMalwareDetected, success: false },
    publish_photo_invalid: { message: t.publishPhotoInvalid, success: false },
    publish_media_unavailable: { message: t.publishMediaUnavailable, success: false },
    publish_media_cleanup_pending: { message: t.publishMediaCleanupPending, success: false },
    published_cleanup_pending: { message: t.publishCleanupPending, success: true },
    publish_unavailable: { message: t.publishUnavailable, success: false },
    publish_error: { message: t.publishError, success: false },
  };
  const publicationFeedback = publicationFeedbackByResult[result];
  const statusFeedbackByResult: Record<string, string> = {
    status_denied: t.statusDenied,
    status_archived: t.statusArchived,
    status_not_found: t.statusNotFound,
    status_unavailable: t.statusUnavailable,
  };
  const statusFeedback = statusFeedbackByResult[result];
  const router = useRouter();
  const [search, setSearch] = useState('');
  const [market, setMarket] = useState('all');
  const [city, setCity] = useState('all');
  const [status, setStatus] = useState<VenueStatus>('all');
  const [sort, setSort] = useState<'newest' | 'oldest'>('newest');
  const [selectedVenue, setSelectedVenue] = useState<AdminVenueRecord | null>(null);
  const [publicationVenue, setPublicationVenue] =
    useState<AdminVenueRecord | null>(null);
  const [requestedPublicationStatus, setRequestedPublicationStatus] =
    useState<'draft' | 'suspended'>('draft');
  const [archiveTarget, setArchiveTarget] = useState<AdminVenueRecord | null>(null);
  const [gallery, setGallery] = useState<{
    venue: AdminVenueRecord;
    index: number;
  } | null>(null);
  const [formError, setFormError] = useState(false);
  const [publishing, setPublishing] = useState(false);
  const [paymentVerificationReference, setPaymentVerificationReference] = useState('');
  const [paymentVerificationMethod, setPaymentVerificationMethod] = useState('');
  const [paymentVerificationError, setPaymentVerificationError] = useState<VerificationErrorKey | null>(null);
  const [paymentVerificationDetails, setPaymentVerificationDetails] = useState<PaymentVerificationDetails | null>(null);
  const [recordingPaymentVerification, setRecordingPaymentVerification] = useState(false);
  const [manualPaymentCheckConfirmed, setManualPaymentCheckConfirmed] = useState(false);
  const [ownerPhoneVerificationBypassed, setOwnerPhoneVerificationBypassed] = useState(false);
  useEffect(() => {
    const venueId = publicationVenue?.id;
    if (!venueId) return;
    let current = true;
    void latestVenuePaymentVerification(venueId).then((result) => {
      if (!current) return;
      if (!result.ok) {
        setPaymentVerificationError('verificationUnavailable');
        return;
      }
      setPaymentVerificationReference(result.reference ?? '');
      setPaymentVerificationDetails(result.paymentDetails);
      setOwnerPhoneVerificationBypassed(result.ownerPhoneVerificationBypassed);
      if (result.stale) setPaymentVerificationError('verificationStale');
    });
    return () => {
      current = false;
    };
  }, [publicationVenue?.id]);

  function openPublicationModal(venue: AdminVenueRecord) {
    setRequestedPublicationStatus(venue.publicationStatus === 'suspended' ? 'suspended' : 'draft');
    setFormError(false);
    setPaymentVerificationReference('');
    setPaymentVerificationMethod('');
    setPaymentVerificationError(null);
    setPaymentVerificationDetails(null);
    setManualPaymentCheckConfirmed(false);
    setOwnerPhoneVerificationBypassed(false);
    setPublishing(false);
    setPublicationVenue(venue);
  }

  async function createPaymentVerificationRecord() {
    if (!publicationVenue) return;
    setRecordingPaymentVerification(true);
    setPaymentVerificationError(null);
    try {
      const requiresManualOwnerOverride = Boolean(
        paymentVerificationDetails && !paymentVerificationDetails.ownerVerified,
      );
      const result = await recordVenuePaymentVerification({
        venueId: publicationVenue.id,
        method: paymentVerificationMethod,
        reason: paymentVerificationMethod,
        reviewedUpdatedAt: paymentVerificationDetails?.updatedAt ?? '',
        confirmVerified: !requiresManualOwnerOverride || manualPaymentCheckConfirmed,
        allowUnverifiedOwner: requiresManualOwnerOverride,
      });
      if (result.ok) {
        setPaymentVerificationReference(result.reference);
        setOwnerPhoneVerificationBypassed(result.ownerPhoneVerificationBypassed);
        return;
      }
      const messageMap: Record<string, VerificationErrorKey> = {
        payment_details_not_ready: 'paymentDetailsNotReady',
        verification_invalid: 'verificationInvalid',
        verification_denied: 'verificationDenied',
        verification_account_data: 'verificationAccountData',
        verification_details_changed: 'verificationDetailsChanged',
        verification_not_found: 'verificationNotFound',
        verification_unavailable: 'verificationUnavailable',
      };
      const errorKey = messageMap[result.message] ?? 'verificationUnavailable';
      setPaymentVerificationError(errorKey);
      if (errorKey === 'verificationDetailsChanged') {
        const latest = await latestVenuePaymentVerification(publicationVenue.id);
        if (latest.ok) setPaymentVerificationDetails(latest.paymentDetails);
      }
    } finally {
      setRecordingPaymentVerification(false);
    }
  }
  const cityOptions = useMemo(
    () => [
      ...new Map(
        venues
          .filter((venue) => market === 'all' || venue.marketId === market)
          .map((venue) => [venue.cityId, venue.cityName]),
      ).entries(),
    ],
    [venues, market],
  );
  const filtered = useMemo(
    () =>
      venues
        .filter((venue) => {
          const needle = search.trim().toLocaleLowerCase(locale);
          const text = [
            venue.name,
            venue.ownerName,
            venue.cityName,
            venue.address,
            venue.area,
          ]
            .join(' ')
            .toLocaleLowerCase(locale);
          return (
            (!needle || text.includes(needle)) &&
            (market === 'all' || venue.marketId === market) &&
            (city === 'all' || venue.cityId === city) &&
            (status === 'all'
              ? venue.publicationStatus !== 'archived'
              : venue.publicationStatus === status)
          );
        })
        .sort((a, b) =>
          sort === 'newest'
            ? b.createdAt.localeCompare(a.createdAt)
            : a.createdAt.localeCompare(b.createdAt),
        ),
    [venues, search, market, city, status, sort, locale],
  );
  const hasFilters = Boolean(
    search ||
    market !== 'all' ||
    city !== 'all' ||
    status !== 'all' ||
    sort !== 'newest',
  );
  const clear = () => {
    setSearch('');
    setMarket('all');
    setCity('all');
    setStatus('all');
    setSort('newest');
  };

  useEffect(() => {
    if (!gallery) return;
    const onKeyDown = (event: KeyboardEvent) => {
      if (event.key === 'Escape') setGallery(null);
      if (event.key === 'ArrowLeft' || event.key === 'ArrowRight') {
        event.preventDefault();
        setGallery((current) =>
          current
            ? {
                ...current,
                index:
                  (current.index +
                    (event.key === 'ArrowRight' ? 1 : -1) +
                    current.venue.photos.length) %
                  current.venue.photos.length,
              }
            : null,
        );
      }
    };
    window.addEventListener('keydown', onKeyDown);
    return () => window.removeEventListener('keydown', onKeyDown);
  }, [gallery]);

  const money = (venue: AdminVenueRecord) =>
    new Intl.NumberFormat(locale, {
      style: 'currency',
      currency: venue.currencyCode,
      maximumFractionDigits: venue.currencyCode === 'TRY' ? 2 : 0,
    }).format(
      venue.currencyCode === 'TRY'
        ? venue.hourlyPriceMinor / 100
        : venue.hourlyPriceMinor,
    );
  const subscriptionMoney = (venue: AdminVenueRecord) => venue.subscriptionMonthlyMinor === null ? null :
    new Intl.NumberFormat(locale, {
      style: 'currency',
      currency: venue.currencyCode,
      maximumFractionDigits: venue.currencyCode === 'TRY' ? 2 : 0,
    }).format(venue.currencyCode === 'TRY'
      ? venue.subscriptionMonthlyMinor / 100
      : venue.subscriptionMonthlyMinor);
  const subscriptionStatusLabel = (venue: AdminVenueRecord) =>
    t.subscriptionStates[venue.archivedAt ? 'archived' : venue.subscriptionStatus] ?? t.subscriptionStates.pending_activation;
  const statusLabel = (value: string) => t.statuses[value] ?? value;
  const publicationStatusUnchanged = Boolean(
    publicationVenue &&
    ['draft', 'suspended'].includes(publicationVenue.publicationStatus) &&
    requestedPublicationStatus === publicationVenue.publicationStatus,
  );

  return (
    <main
      className="shell admin-entity-page admin-fields-page"
      dir={locale === 'ar' ? 'rtl' : 'ltr'}
    >
      <header className="admin-applications-heading admin-entity-heading">
        <div>
          <p className="eyebrow">SAHA · ADMIN</p>
          <h1>{t.title}</h1>
          <p>{t.subtitle}</p>
        </div>
        <div className="admin-entity-heading-actions">
          <button
            type="button"
            className="secondary-button admin-entity-refresh"
            onClick={() => router.refresh()}
          >
            <span aria-hidden="true">↻</span>
            {t.refresh}
          </button>
        </div>
      </header>

      <section
        className="admin-applications-stats admin-entity-stats"
        aria-label={t.title}
      >
        {(
          [
            ['all', t.all, metrics.total, 'field'],
            ['draft', t.draft, metrics.draft, 'clock'],
            ['pending_review', t.pending, metrics.pending, 'clock'],
            ['published', t.published, metrics.published, 'check'],
            ['suspended', locale === 'en' ? 'Suspended' : t.suspended, metrics.suspended, 'pause'],
            ['archived', t.archived, metrics.archived, 'field'],
          ] as const
        ).map(([key, label, value, icon]) => (
          <button
            key={key}
            type="button"
            className={`admin-applications-stat admin-entity-stat${status === key ? ' is-selected' : ''}`}
            onClick={() =>
              setStatus((current) => (current === key ? 'all' : key))
            }
            aria-pressed={status === key}
          >
            <span className="admin-applications-stat-icon">
              <Icon name={icon} />
            </span>
            <span className="admin-applications-stat-label">{label}</span>
            <strong>{value}</strong>
          </button>
        ))}
        <Link className="primary-button admin-venue-add-action" href={`/${locale}/admin/venues/new`}>
          + {locale === 'en' ? 'New field' : t.add}
        </Link>
      </section>

      {result === 'saved' && (
        <p className="admin-applications-feedback is-success" role="status">
          {t.saved}
        </p>
      )}
      {result === 'error' && (
        <p className="admin-applications-feedback is-error" role="alert">
          {t.failed}
        </p>
      )}
      {result === 'invalid' && (
        <p className="admin-applications-feedback is-error" role="alert">
          {t.invalid}
        </p>
      )}
      {statusFeedback && (
        <p className="admin-applications-feedback is-error" role="alert">
          {statusFeedback}
        </p>
      )}
      {publicationFeedback && (
        <p
          className={'admin-applications-feedback ' + (publicationFeedback.success ? 'is-success' : 'is-error')}
          role={publicationFeedback.success ? 'status' : 'alert'}
        >
          {publicationFeedback.message}
        </p>
      )}
      {result === 'archived' && <p className="admin-applications-feedback is-success" role="status">{t.archivedFeedback}</p>}
      {result === 'archive_error' && <p className="admin-applications-feedback is-error" role="alert">{t.archiveFailed}</p>}
      {failed ? (
        <section className="admin-applications-state" role="alert">
          <span className="admin-applications-state-icon">
            <Icon name="field" />
          </span>
          <h2>{t.error}</h2>
        </section>
      ) : (
        <>
          <section
            className="admin-applications-toolbar admin-entity-toolbar"
            aria-label={`${t.title} filters`}
          >
            <label className="admin-applications-search">
              <Icon name="search" />
              <span className="sr-only">{t.search}</span>
              <input
                type="search"
                value={search}
                onChange={(event) => setSearch(event.target.value)}
                placeholder={t.searchHint}
              />
            </label>
            <label>
              {t.market}
              <select
                value={market}
                onChange={(event) => {
                  setMarket(event.target.value);
                  setCity('all');
                }}
              >
                <option value="all">{t.all}</option>
                <option value="IQ">{t.iraq}</option>
                <option value="TR">{t.turkey}</option>
              </select>
            </label>
            <label>
              {t.city}
              <select
                value={city}
                onChange={(event) => setCity(event.target.value)}
              >
                <option value="all">{t.all}</option>
                {cityOptions.map(([id, name]) => (
                  <option value={id} key={id}>
                    {name}
                  </option>
                ))}
              </select>
            </label>
            <label>
              {t.status}
              <select
                value={status}
                onChange={(event) =>
                  setStatus(event.target.value as VenueStatus)
                }
              >
                <option value="all">{t.all}</option>
                {(
                  ['draft', 'pending_review', 'published', 'suspended', 'archived'] as const
                ).map((value) => (
                  <option key={value} value={value}>
                    {statusLabel(value)}
                  </option>
                ))}
              </select>
            </label>
            <label>
              {t.sort}
              <select
                value={sort}
                onChange={(event) =>
                  setSort(event.target.value as 'newest' | 'oldest')
                }
              >
                <option value="newest">{t.newest}</option>
                <option value="oldest">{t.oldest}</option>
              </select>
            </label>
            {hasFilters && (
              <button
                type="button"
                className="admin-applications-clear"
                onClick={clear}
              >
                {t.clear}
              </button>
            )}
          </section>
          <div className="admin-applications-results-row">
            <p>
              <strong>{filtered.length}</strong> {t.matching}
            </p>
          </div>
          {filtered.length ? (
            <section
              className="admin-applications-list admin-entity-grid"
              aria-live="polite"
            >
              {filtered.map((venue, index) => (
                <article
                  className="admin-application-card admin-venue-card"
                  key={venue.id}
                  style={{ animationDelay: `${Math.min(index * 35, 210)}ms` }}
                  role="button"
                  tabIndex={0}
                  aria-label={`${venue.name}, ${statusLabel(venue.publicationStatus)}`}
                  onClick={() => setSelectedVenue(venue)}
                  onKeyDown={(event) => {
                    if (event.target !== event.currentTarget) return;
                    if (event.key === 'Enter' || event.key === ' ') {
                      event.preventDefault();
                      setSelectedVenue(venue);
                    }
                  }}
                >
                  <VenuePhotos
                    venue={venue}
                    labels={t}
                    onOpen={(photoIndex) =>
                      setGallery({ venue, index: photoIndex })
                    }
                  />
                  <div className="admin-venue-card-head">
                    <div className="admin-venue-card-title">
                      <h2>{venue.name}</h2>
                      <p>
                        <Icon name="pin" />
                        {[venue.cityName, venue.area]
                          .filter(Boolean)
                          .join(' · ') ||
                          (venue.marketId === 'IQ' ? t.iraq : t.turkey)}
                      </p>
                    </div>
                    <span
                      className="status-pill admin-entity-status"
                      data-status={venue.publicationStatus}
                    >
                      <i aria-hidden="true" />
                      {statusLabel(venue.publicationStatus)}
                    </span>
                    <span className={`admin-venue-app-visibility${venue.publicationStatus === 'published' ? ' is-visible' : ''}`}>
                      <i aria-hidden="true" />
                      {venue.publicationStatus === 'published' ? t.inApp : t.notInApp}
                    </span>
                  </div>
                  <p className="admin-venue-address">{venue.address}</p>
                  <div className="admin-venue-meta">
                    <div>
                      <span>{t.owner}</span>
                      <strong>
                        {venue.ownerName ||
                          (venue.ownerAssigned
                            ? t.ownerUnavailable
                            : t.noOwner)}
                      </strong>
                    </div>
                    <div>
                      <span>{t.hourly}</span>
                      <strong>{money(venue)}</strong>
                    </div>
                  </div>
                  <div className="admin-venue-subscription">
                    <span>{t.subscription}</span>
                    {venue.subscriptionMonthlyMinor === null ? <strong>{t.subscriptionMissing}</strong> : <><strong>{subscriptionMoney(venue)} {t.monthly}</strong><small>{subscriptionStatusLabel(venue)}</small></>}
                  </div>
                  <div className="admin-venue-footer">
                    <Link
                      className="secondary-button"
                      href={`/${locale}/admin/venues/${venue.id}`}
                    >
                      {t.details}
                    </Link>
                    {venue.publicationStatus !== 'archived' && <button
                      className="admin-venue-manage"
                      type="button"
                      onClick={() => {
                        setFormError(false);
                        openPublicationModal(venue);
                      }}
                    >
                      <Icon name="check" />
                      {t.publication}
                    </button>}
                    {venue.publicationStatus !== 'archived' && <button
                      className="admin-venue-archive"
                      type="button"
                      onClick={() => setArchiveTarget(venue)}
                    >
                      {t.archiveAction}
                    </button>}
                  </div>
                </article>
              ))}
            </section>
          ) : (
            <section className="admin-applications-state">
              <span className="admin-applications-state-icon">
                <Icon name="field" />
              </span>
              <h2>{venues.length ? t.noResults : t.empty}</h2>
              {hasFilters && (
                <button
                  type="button"
                  className="secondary-button"
                  onClick={clear}
                >
                  {t.clear}
                </button>
              )}
            </section>
          )}
        </>
      )}

      {selectedVenue && (
        <div
          className="admin-applications-dialog-backdrop"
          onMouseDown={(event) => {
            if (event.target === event.currentTarget) setSelectedVenue(null);
          }}
        >
          <section
            className="admin-applications-dialog admin-entity-dialog admin-venue-detail-dialog"
            role="dialog"
            aria-modal="true"
            aria-labelledby="venue-detail-title"
          >
            <button type="button" className="admin-applications-dialog-close" aria-label={t.cancel} onClick={() => setSelectedVenue(null)}><Icon name="close" /></button>
            <h2 id="venue-detail-title">{selectedVenue.name}</h2>
            <p className="admin-entity-dialog-subtitle">{statusLabel(selectedVenue.publicationStatus)} · {selectedVenue.cityName}</p>
            <dl className="admin-venue-detail-list">
              <div><dt>{t.owner}</dt><dd>{selectedVenue.ownerName || (selectedVenue.ownerAssigned ? t.ownerUnavailable : t.noOwner)}</dd></div>
              <div><dt>{t.hourly}</dt><dd>{money(selectedVenue)} / hour</dd></div>
              <div><dt>{t.subscription}</dt><dd>{selectedVenue.subscriptionMonthlyMinor === null ? t.subscriptionMissing : `${subscriptionMoney(selectedVenue)} ${t.monthly} · ${subscriptionStatusLabel(selectedVenue)}`}</dd></div>
            </dl>
            <div className="admin-venue-detail-actions">
              <Link className="secondary-button" href={`/${locale}/admin/venues/${selectedVenue.id}`}>{t.details}</Link>
              {selectedVenue.publicationStatus !== 'archived' && <button className="secondary-button" type="button" onClick={() => { setSelectedVenue(null); openPublicationModal(selectedVenue); }}>{t.publication}</button>}
              {selectedVenue.publicationStatus !== 'archived' && <button className="admin-venue-archive" type="button" onClick={() => { setSelectedVenue(null); setArchiveTarget(selectedVenue); }}>{t.archiveAction}</button>}
              <button className="secondary-button" type="button" onClick={() => setSelectedVenue(null)}>{t.cancel}</button>
            </div>
          </section>
        </div>
      )}

      {publicationVenue && (
        <div
          className="admin-applications-dialog-backdrop"
          onMouseDown={(event) => {
            if (event.target === event.currentTarget) setPublicationVenue(null);
          }}
        >
          <section
            className="admin-applications-dialog admin-entity-dialog admin-publication-dialog"
            role="dialog"
            aria-modal="true"
            aria-labelledby="venue-publication-title"
          >
            <button
              type="button"
              className="admin-applications-dialog-close"
              aria-label={t.cancel}
              onClick={() => setPublicationVenue(null)}
            >
              <Icon name="close" />
            </button>
            <p className="eyebrow">{t.publication}</p>
            <h2 id="venue-publication-title">{t.modalTitle}</h2>
            <p className="admin-entity-dialog-subtitle">
              {publicationVenue.name}
            </p>
            <div className="admin-entity-status-summary">
              <span>{t.current}</span>
              <strong>{statusLabel(publicationVenue.publicationStatus)}</strong>
            </div>
            {['draft', 'suspended'].includes(publicationVenue.publicationStatus) && (
              <div className="admin-publication-gate">
                <p className="admin-entity-blocked-note">{t.publishingNotice}</p>
                <form
                  action={publishVenue}
                  onSubmit={(event) => {
                    const data = new FormData(event.currentTarget);
                    const requiredText = ['reason', 'paymentDestinationReference'];
                    const validText = requiredText.every((key) => {
                      const value = data.get(key);
                      return typeof value === 'string' && value.trim().length >= (key === 'reason' ? 1 : 3);
                    });
                    const allConfirmed = ['confirmTrialStart']
                      .every((key) => data.get(key) === 'on');
                    if (!validText || !allConfirmed) {
                      event.preventDefault();
                      setFormError(true);
                      return;
                    }
                    setPublishing(true);
                  }}
                >
                  <input type="hidden" name="locale" value={locale} />
                  <input type="hidden" name="venueId" value={publicationVenue.id} />
                  <input type="hidden" name="paymentDestinationReference" value={paymentVerificationReference} />
                  <input type="hidden" name="confirmMediaScan" value="on" />
                  <input type="hidden" name="confirmPaymentDestination" value={paymentVerificationReference ? 'on' : ''} />
                    <h3>{t.paymentDetailsTitle}</h3>
                    {paymentVerificationDetails ? (
                      <dl className="admin-payment-verification-details">
                        <div><dt>{t.paymentAccountHolder}</dt><dd>{paymentVerificationDetails.accountHolderName}</dd></div>
                        <div><dt>{t.paymentBank}</dt><dd>{paymentVerificationDetails.bankName}</dd></div>
                        <div><dt>{t.paymentIban}</dt><dd dir="ltr" translate="no">{paymentVerificationDetails.iban}</dd></div>
                      </dl>
                    ) : (
                      <p className="admin-entity-blocked-note">{t.paymentDetailsUnavailable}</p>
                    )}
                    {paymentVerificationDetails && !paymentVerificationDetails.ownerVerified && (
                      <p className="admin-entity-blocked-note" role="status">{t.paymentOwnerVerificationPending}</p>
                    )}
                    {paymentVerificationDetails ? (
                      <>
                        <label>
                          {t.verificationMethod}
                          <textarea
                            required
                            minLength={3}
                            maxLength={120}
                            placeholder={t.verificationMethodPlaceholder}
                            value={paymentVerificationMethod}
                            onChange={(event) => {
                              setPaymentVerificationMethod(event.target.value);
                              setPaymentVerificationReference('');
                              setPaymentVerificationError(null);
                              setManualPaymentCheckConfirmed(false);
                              setOwnerPhoneVerificationBypassed(false);
                            }}
                          />
                          <small className="admin-entity-field-hint">{t.verificationMethodHint}</small>
                        </label>
                        {!paymentVerificationDetails.ownerVerified && (
                          <label className="admin-entity-attestation">
                            <input
                              type="checkbox"
                              checked={manualPaymentCheckConfirmed}
                              onChange={(event) => {
                                setManualPaymentCheckConfirmed(event.target.checked);
                                setPaymentVerificationReference('');
                                setPaymentVerificationError(null);
                              }}
                            />
                            <span>{t.manualVerificationConsent}</span>
                          </label>
                        )}
                        <button
                          type="button"
                          className="secondary-button"
                          disabled={recordingPaymentVerification || paymentVerificationMethod.trim().length < 3 || Boolean(paymentVerificationReference) || (!paymentVerificationDetails.ownerVerified && !manualPaymentCheckConfirmed)}
                          onClick={createPaymentVerificationRecord}
                        >
                          {recordingPaymentVerification ? t.recordingVerification : t.recordVerification}
                        </button>
                      </>
                    ) : null}
                  {paymentVerificationReference && !paymentVerificationError && (
                    <p className="admin-entity-field-hint" role="status">
                      {t.paymentCheckSaved}{ownerPhoneVerificationBypassed ? ` ${t.paymentOwnerPhoneRemainsUnverified}` : ''}
                    </p>
                  )}
                  {paymentVerificationError && (
                    <p className="admin-applications-feedback is-error" role="alert">
                      {t[paymentVerificationError]}
                    </p>
                  )}
                  <label className="admin-entity-attestation">
                    <input name="confirmTrialStart" type="checkbox" required onChange={() => setFormError(false)} />
                    <span>{t.confirmTrial}</span>
                  </label>
                  <label>
                    {t.reason}
                    <textarea name="reason" required minLength={1} maxLength={500} placeholder={t.publishReasonHint} onChange={() => setFormError(false)} />
                  </label>
                  {formError && (
                    <p className="admin-applications-feedback is-error" role="alert">
                      {t.publishInvalid}
                    </p>
                  )}
                  {!paymentVerificationReference && (
                    <p id="venue-publish-disabled-hint" className="admin-entity-blocked-note" role="status">
                      {t.publishDisabledHint}
                    </p>
                  )}
                  <div className="admin-applications-dialog-actions">
                    <button type="button" className="secondary-button" onClick={() => setPublicationVenue(null)}>{t.cancel}</button>
                    <button type="submit" className="primary-button" aria-describedby={!paymentVerificationReference ? 'venue-publish-disabled-hint' : undefined} disabled={!paymentVerificationReference || publishing}>
                      {publishing ? t.publishing : t.publishAction}
                    </button>
                  </div>
                </form>
              </div>
            )}
            <form
              action={setVenuePublication}
              onSubmit={(event) => {
                const data = new FormData(event.currentTarget);
                const reason = data.get('reason');
                if (typeof reason !== 'string' || !reason.trim()) {
                  event.preventDefault();
                  setFormError(true);
                  return;
                }
                if (
                  publicationVenue &&
                  ['draft', 'suspended'].includes(publicationVenue.publicationStatus) &&
                  requestedPublicationStatus === publicationVenue.publicationStatus
                ) {
                  event.preventDefault();
                }
              }}
            >
              <input type="hidden" name="locale" value={locale} />
              <input type="hidden" name="venueId" value={publicationVenue.id} />
              <label>
                {t.requested}
                <select
                  name="status"
                  value={requestedPublicationStatus}
                  onChange={(event) => setRequestedPublicationStatus(event.target.value as 'draft' | 'suspended')}
                >
                  <option value="draft">{t.actionDraft}</option>
                  <option value="suspended">{t.actionSuspended}</option>
                </select>
              </label>
              {publicationStatusUnchanged && (
                <p className="admin-entity-blocked-note" role="status">{t.statusUnchanged}</p>
              )}
              <label>
                {t.reason}
                <textarea
                  name="reason"
                  required
                  minLength={1}
                  maxLength={500}
                  placeholder={t.reasonHint}
                  onChange={() => setFormError(false)}
                />
              </label>
              {formError && (
                <p
                  className="admin-applications-feedback is-error"
                  role="alert"
                >
                  {t.invalid}
                </p>
              )}
              <div className="admin-applications-dialog-actions admin-venue-status-actions">
                <button
                  type="button"
                  className="secondary-button"
                  onClick={() => setPublicationVenue(null)}
                >
                  {t.cancel}
                </button>
                <button type="submit" className="primary-button" disabled={publicationStatusUnchanged}>
                  {t.save}
                </button>
              </div>
            </form>
          </section>
        </div>
      )}

      {archiveTarget && (
        <div
          className="admin-applications-dialog-backdrop"
          onMouseDown={(event) => {
            if (event.target === event.currentTarget) setArchiveTarget(null);
          }}
        >
          <section
            className="admin-applications-dialog admin-entity-dialog"
            role="dialog"
            aria-modal="true"
            aria-labelledby="venue-archive-title"
          >
            <button type="button" className="admin-applications-dialog-close" aria-label={t.cancel} onClick={() => setArchiveTarget(null)}><Icon name="close" /></button>
            <p className="eyebrow">{t.archiveAction}</p>
            <h2 id="venue-archive-title">{t.archiveTitle}</h2>
            <p className="admin-entity-dialog-subtitle">{archiveTarget.name}</p>
            <p className="admin-venue-archive-hint">{t.archiveHint}</p>
            <form action={archiveVenue}>
              <input type="hidden" name="locale" value={locale} />
              <input type="hidden" name="venueId" value={archiveTarget.id} />
              <label>{t.reason}<textarea name="reason" required minLength={1} maxLength={500} placeholder={t.archiveReasonHint} onChange={() => setFormError(false)} /></label>
              {formError && <p className="admin-applications-feedback is-error" role="alert">{t.invalid}</p>}
              <div className="admin-applications-dialog-actions">
                <button type="button" className="secondary-button" onClick={() => setArchiveTarget(null)}>{t.cancel}</button>
                <button type="submit" className="primary-button admin-venue-archive-confirm">{t.archiveConfirm}</button>
              </div>
            </form>
          </section>
        </div>
      )}

      {gallery && (
        <div
          className="admin-venue-gallery-backdrop"
          role="dialog"
          aria-modal="true"
          aria-label={gallery.venue.name}
          onMouseDown={(event) => {
            if (event.target === event.currentTarget) setGallery(null);
          }}
        >
          <button
            type="button"
            className="admin-venue-gallery-close"
            onClick={() => setGallery(null)}
            aria-label={t.close}
          >
            <Icon name="close" />
          </button>
          {gallery.venue.photos.length > 1 && (
            <button
              type="button"
              className="admin-venue-gallery-nav is-prev"
              onClick={() =>
                setGallery((current) =>
                  current
                    ? {
                        ...current,
                        index:
                          (current.index - 1 + current.venue.photos.length) %
                          current.venue.photos.length,
                      }
                    : null,
                )
              }
              aria-label={t.previousPhoto}
            >
              <Icon name="left" />
            </button>
          )}
          <figure>
            <Image
              src={gallery.venue.photos[gallery.index]?.url ?? ''}
              alt={
                gallery.venue.photos[gallery.index]?.caption ||
                gallery.venue.name
              }
              width={1600}
              height={1200}
              unoptimized
              onError={(event) => {
                event.currentTarget.style.visibility = 'hidden';
              }}
            />
            <figcaption>
              {gallery.venue.photos[gallery.index]?.caption ||
                gallery.venue.name}
              <span>
                {gallery.index + 1} / {gallery.venue.photos.length}
              </span>
            </figcaption>
          </figure>
          {gallery.venue.photos.length > 1 && (
            <button
              type="button"
              className="admin-venue-gallery-nav is-next"
              onClick={() =>
                setGallery((current) =>
                  current
                    ? {
                        ...current,
                        index:
                          (current.index + 1) % current.venue.photos.length,
                      }
                    : null,
                )
              }
              aria-label={t.nextPhoto}
            >
              <Icon name="right" />
            </button>
          )}
        </div>
      )}
    </main>
  );
}
