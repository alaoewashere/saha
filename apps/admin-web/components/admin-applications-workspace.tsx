'use client';

import { useCallback, useEffect, useMemo, useRef, useState } from 'react';
import Link from 'next/link';
import Image from 'next/image';
import { createPortal, useFormStatus } from 'react-dom';
import { venueFacilityGroups } from '@saha/localization';
import { reviewVenueApplication } from '../app/[locale]/admin/(protected)/actions';
import styles from './admin-application-details-drawer.module.css';

type Locale = 'en' | 'tr' | 'ar';
type Status = 'submitted' | 'changes_requested' | 'approved' | 'rejected';

export type ApplicationRecord = {
  id: string;
  applicantId: string;
  applicantName: string;
  applicantPhone: string;
  marketId: string;
  cityId: string;
  cityName: string;
  displayName: string;
  area: string;
  address: string;
  latitude: number | null;
  longitude: number | null;
  description: string;
  hourlyPriceMinor: number;
  currencyCode: string;
  status: Status;
  reviewReason: string;
  reviewedStepKeys: string[];
  createdAt: string;
  reviewedAt: string | null;
  venueId: string | null;
  facilities: string[];
  openingHours: { opens?: string; closes?: string } | null;
  paymentDetails: { accountHolderName: string; bankName: string; iban: string } | null;
  auditEvents: {
    id: number;
    action: string;
    actorRole: string;
    reason: string;
    createdAt: string;
  }[];
  photos: { name: string; url: string }[];
};

type Props = {
  locale: Locale;
  applications: ApplicationRecord[];
  result: string;
  failed: boolean;
  applicantProfilesUnavailable: boolean;
  auditEventsUnavailable: boolean;
  total: number | null;
};

const copy = {
  en: {
    title: 'Venue applications',
    intro: 'Review and manage football field applications across SAHA.',
    overview: 'Overview',
    total: 'Total applications',
    pending: 'Pending review',
    changes: 'Changes requested',
    approved: 'Approved',
    rejected: 'Rejected',
    search: 'Search applications',
    searchHint: 'Venue, owner, phone, city or application ID',
    status: 'Status',
    market: 'Market',
    city: 'City',
    sort: 'Sort',
    all: 'All',
    allMarkets: 'All markets',
    allCities: 'All cities',
    newest: 'Newest first',
    oldest: 'Oldest first',
    refresh: 'Refresh',
    clear: 'Clear filters',
    showing: 'Showing',
    results: 'applications',
    address: 'Address',
    area: 'Area',
    price: 'Requested hourly price',
    hourlyPrice: 'Hourly price',
    ownerNameField: 'Name',
    ownerPhoneField: 'Phone',
    submittedAt: 'Submitted',
    owner: 'Applicant',
    noOwnerName: 'Applicant profile',
    phoneUnavailable: 'No phone provided',
    viewDetails: 'View details',
    reviewApplication: 'Review application',
    details: 'Application details',
    venueOverview: 'Venue',
    submittedByApplicant: 'Submitted by the applicant',
    drawerReject: 'Reject',
    drawerNeedsChanges: 'Needs changes',
    drawerApprove: 'Approve',
    viewAssociatedVenue: 'View associated venue',
    copyPhone: 'Copy phone',
    requestedSteps: 'Steps requested',
    ownerInformation: 'Owner',
    timeline: 'Timeline',
    byApplicant: 'Applicant',
    byOwner: 'Venue owner',
    byAdmin: 'Super Admin',
    bySystem: 'System',
    submittedEvent: 'Application submitted',
    currentStatus: 'Current status',
    reviewReason: 'Review note',
    noReviewReason: 'No review note recorded',
    historyUnavailable: 'Audit history is unavailable right now.',
    location: 'Location',
    openMap: 'Open map',
    photos: 'Photos',
    photo: 'Photo',
    previousPhoto: 'Previous photo',
    nextPhoto: 'Next photo',
    closeGallery: 'Close photo gallery',
    facilities: 'Facilities',
    operatingHours: 'Operating hours',
    description: 'Description',
    reference: 'Application reference',
    close: 'Close details',
    back: 'Overview',
    review: 'Review decision',
    reason: 'Reason (required)',
    reasonHint: 'Add a clear reason to keep the review record actionable.',
    stepChanges:
      'For a change request, select the steps the owner needs to update.',
    approve: 'Approve and assign owner',
    requestChanges: 'Request changes',
    reject: 'Reject application',
    confirmApprove: 'Confirm approval',
    confirmReject: 'Confirm rejection',
    approvalSuccessTitle: 'Application approved',
    approvalSuccessBody: '{venue} can now be published once its photos are checked.',
    approvalEffect:
      'This creates a field listing and assigns its management to the applicant. Publication remains a separate action.',
    rejectionEffect:
      'This records a final rejection with the reason in the application audit history.',
    cancel: 'Cancel',
    copyIban: 'Copy IBAN',
    copied: 'Copied',
    copyFailed: 'Could not copy',
    paymentUnavailable: 'No payment details were submitted.',
    saved: 'Review saved. The application status has been updated.',
    error:
      'Review could not be saved. Check the application state and authorization.',
    invalid:
      'Add a valid reason. Change requests also need at least one selected step.',
    loadingError:
      'Applications could not be loaded. Check the connection and try again.',
    profileError: 'Some applicant profile details are unavailable.',
    empty: 'No applications have been submitted yet.',
    noPending: 'There are no applications awaiting review.',
    noResults: 'No applications match these filters.',
    reset: 'Reset filters',
    stepLabels: [
      'Owner name',
      'Market',
      'Phone number',
      'City',
      'Field name',
      'Location',
      'Address details',
      'Price and hours',
      'Photos and facilities',
      'Review and submit',
    ],
    statusLabels: {
      submitted: 'Waiting for review',
      changes_requested: 'Changes requested',
      approved: 'Approved',
      rejected: 'Rejected',
    },
    marketNames: { IQ: 'Iraq', TR: 'Türkiye' },
    profileUnavailable: 'Applicant profile details could not be loaded.',
    countUnavailable: '—',
    waitingFilter: 'Waiting',
    changesFilter: 'Needs changes',
  },
  tr: {
    title: 'Saha başvuruları',
    intro: 'SAHA genelindeki futbol sahası başvurularını inceleyin ve yönetin.',
    overview: 'Genel bakış',
    total: 'Toplam başvuru',
    pending: 'İnceleme bekliyor',
    changes: 'Değişiklik istendi',
    approved: 'Onaylandı',
    rejected: 'Reddedildi',
    search: 'Başvurularda ara',
    searchHint: 'Saha, sahip, telefon, şehir veya başvuru kimliği',
    status: 'Durum',
    market: 'Pazar',
    city: 'Şehir',
    sort: 'Sıralama',
    all: 'Tümü',
    allMarkets: 'Tüm pazarlar',
    allCities: 'Tüm şehirler',
    newest: 'En yeni',
    oldest: 'En eski',
    refresh: 'Yenile',
    clear: 'Filtreleri temizle',
    showing: 'Gösterilen',
    results: 'başvuru',
    address: 'Adres',
    area: 'Bölge',
    price: 'İstenen saatlik fiyat',
    hourlyPrice: 'Saatlik fiyat',
    ownerNameField: 'Ad',
    ownerPhoneField: 'Telefon',
    submittedAt: 'Gönderim',
    owner: 'Başvuru sahibi',
    noOwnerName: 'Başvuru sahibi profili',
    phoneUnavailable: 'Telefon belirtilmedi',
    viewDetails: 'Detayları görüntüle',
    reviewApplication: 'Başvuruyu incele',
    details: 'Başvuru detayları',
    venueOverview: 'Saha',
    submittedByApplicant: 'Başvuru sahibi tarafından gönderildi',
    drawerReject: 'Reddet',
    drawerNeedsChanges: 'Düzeltme iste',
    drawerApprove: 'Onayla',
    viewAssociatedVenue: 'Bağlı sahayı görüntüle',
    copyPhone: 'Telefonu kopyala',
    requestedSteps: 'İstenen adımlar',
    ownerInformation: 'Sahip',
    timeline: 'Zaman çizelgesi',
    byApplicant: 'Başvuru sahibi',
    byOwner: 'Saha sahibi',
    byAdmin: 'Süper yönetici',
    bySystem: 'Sistem',
    submittedEvent: 'Başvuru gönderildi',
    currentStatus: 'Güncel durum',
    reviewReason: 'İnceleme notu',
    noReviewReason: 'İnceleme notu yok',
    historyUnavailable: 'Denetim geçmişi şu anda kullanılamıyor.',
    location: 'Konum',
    openMap: 'Haritada aç',
    photos: 'Fotoğraflar',
    photo: 'Fotoğraf',
    previousPhoto: 'Önceki fotoğraf',
    nextPhoto: 'Sonraki fotoğraf',
    closeGallery: 'Fotoğraf galerisini kapat',
    facilities: 'Olanaklar',
    operatingHours: 'Çalışma saatleri',
    description: 'Açıklama',
    reference: 'Başvuru kodu',
    close: 'Detayları kapat',
    back: 'Genel bakış',
    review: 'İnceleme kararı',
    reason: 'Gerekçe (zorunlu)',
    reasonHint: 'İnceleme kaydının anlaşılır olması için gerekçe ekleyin.',
    stepChanges: 'Değişiklik isteğinde güncellenmesi gereken adımları seçin.',
    approve: 'Onayla ve sahibi ata',
    requestChanges: 'Değişiklik iste',
    reject: 'Başvuruyu reddet',
    confirmApprove: 'Onayı doğrula',
    confirmReject: 'Reddetmeyi doğrula',
    approvalSuccessTitle: 'Başvuru onaylandı',
    approvalSuccessBody: '{venue}, fotoğrafları kontrol edildikten sonra yayınlanabilir.',
    approvalEffect:
      'Bu işlem bir saha ilanı oluşturur ve yönetimini başvuru sahibine atar. Yayınlama ayrı bir işlemdir.',
    rejectionEffect:
      'Bu işlem başvuruyu gerekçesiyle birlikte denetim geçmişine kaydederek reddeder.',
    cancel: 'İptal',
    copyIban: 'IBAN\'ı kopyala',
    copied: 'Kopyalandı',
    copyFailed: 'Kopyalanamadı',
    paymentUnavailable: 'Ödeme bilgisi gönderilmedi.',
    saved: 'İnceleme kaydedildi. Başvuru durumu güncellendi.',
    error: 'İnceleme kaydedilemedi. Durumu ve yetkiyi kontrol edin.',
    invalid:
      'Geçerli bir gerekçe girin. Değişiklik isteği için en az bir adım seçin.',
    loadingError:
      'Başvurular yüklenemedi. Bağlantıyı kontrol edip yeniden deneyin.',
    profileError: 'Bazı başvuru sahibi bilgileri kullanılamıyor.',
    empty: 'Henüz başvuru gönderilmedi.',
    noPending: 'İnceleme bekleyen başvuru yok.',
    noResults: 'Bu filtrelerle eşleşen başvuru yok.',
    reset: 'Filtreleri sıfırla',
    stepLabels: [
      'Sahip adı',
      'Pazar',
      'Telefon numarası',
      'Şehir',
      'Saha adı',
      'Konum',
      'Adres bilgileri',
      'Fiyat ve saatler',
      'Fotoğraflar ve olanaklar',
      'İncele ve gönder',
    ],
    statusLabels: {
      submitted: 'İnceleme bekliyor',
      changes_requested: 'Değişiklik istendi',
      approved: 'Onaylandı',
      rejected: 'Reddedildi',
    },
    marketNames: { IQ: 'Irak', TR: 'Türkiye' },
    profileUnavailable: 'Başvuru sahibi profili yüklenemedi.',
    countUnavailable: '—',
    waitingFilter: 'Bekliyor',
    changesFilter: 'Düzeltme gerekli',
  },
  ar: {
    title: 'طلبات الملاعب',
    intro: 'راجع طلبات ملاعب كرة القدم وأدرها عبر SAHA.',
    overview: 'نظرة عامة',
    total: 'إجمالي الطلبات',
    pending: 'بانتظار المراجعة',
    changes: 'تعديلات مطلوبة',
    approved: 'مقبول',
    rejected: 'مرفوض',
    search: 'ابحث في الطلبات',
    searchHint: 'الملعب أو المالك أو الهاتف أو المدينة أو رقم الطلب',
    status: 'الحالة',
    market: 'السوق',
    city: 'المدينة',
    sort: 'الترتيب',
    all: 'الكل',
    allMarkets: 'كل الأسواق',
    allCities: 'كل المدن',
    newest: 'الأحدث أولاً',
    oldest: 'الأقدم أولاً',
    refresh: 'تحديث',
    clear: 'مسح عوامل التصفية',
    showing: 'عرض',
    results: 'طلبات',
    address: 'العنوان',
    area: 'المنطقة',
    price: 'السعر المطلوب للساعة',
    hourlyPrice: 'السعر بالساعة',
    ownerNameField: 'الاسم',
    ownerPhoneField: 'الهاتف',
    submittedAt: 'تاريخ الإرسال',
    owner: 'مقدم الطلب',
    noOwnerName: 'ملف مقدم الطلب',
    phoneUnavailable: 'لم يُضف رقم هاتف',
    viewDetails: 'عرض التفاصيل',
    reviewApplication: 'مراجعة الطلب',
    details: 'تفاصيل الطلب',
    venueOverview: 'الملعب',
    submittedByApplicant: 'أرسله مقدم الطلب',
    drawerReject: 'رفض',
    drawerNeedsChanges: 'طلب تعديلات',
    drawerApprove: 'موافقة',
    viewAssociatedVenue: 'عرض الملعب المرتبط',
    copyPhone: 'نسخ الهاتف',
    requestedSteps: 'الخطوات المطلوبة',
    ownerInformation: 'المالك',
    timeline: 'الجدول الزمني',
    byApplicant: 'مقدم الطلب',
    byOwner: 'مالك الملعب',
    byAdmin: 'المشرف العام',
    bySystem: 'النظام',
    submittedEvent: 'تم إرسال الطلب',
    currentStatus: 'الحالة الحالية',
    reviewReason: 'ملاحظة المراجعة',
    noReviewReason: 'لا توجد ملاحظة مراجعة مسجلة',
    historyUnavailable: 'سجل التدقيق غير متاح حالياً.',
    location: 'الموقع',
    openMap: 'افتح الخريطة',
    photos: 'الصور',
    photo: 'صورة',
    previousPhoto: 'الصورة السابقة',
    nextPhoto: 'الصورة التالية',
    closeGallery: 'إغلاق معرض الصور',
    facilities: 'المرافق',
    operatingHours: 'ساعات العمل',
    description: 'الوصف',
    reference: 'مرجع الطلب',
    close: 'إغلاق التفاصيل',
    back: 'نظرة عامة',
    review: 'قرار المراجعة',
    reason: 'السبب (مطلوب)',
    reasonHint: 'أضف سبباً واضحاً ليكون سجل المراجعة مفيداً.',
    stepChanges: 'عند طلب التعديلات، حدد الخطوات المطلوب من المالك تحديثها.',
    approve: 'موافقة وتعيين المالك',
    requestChanges: 'طلب تعديلات',
    reject: 'رفض الطلب',
    confirmApprove: 'تأكيد الموافقة',
    confirmReject: 'تأكيد الرفض',
    approvalSuccessTitle: 'تمت الموافقة على الطلب',
    approvalSuccessBody: 'يمكن نشر {venue} بعد التحقق من صوره.',
    approvalEffect:
      'ينشئ هذا الإجراء إعلاناً للملعب ويمنح مقدم الطلب صلاحية إدارته. يبقى النشر إجراءً منفصلاً.',
    rejectionEffect: 'يسجل هذا الإجراء الرفض وسببه في سجل تدقيق الطلب.',
    cancel: 'إلغاء',
    copyIban: 'نسخ IBAN',
    copied: 'تم النسخ',
    copyFailed: 'تعذر النسخ',
    paymentUnavailable: 'لم تُرسل بيانات الدفع.',
    saved: 'تم حفظ المراجعة وتحديث حالة الطلب.',
    error: 'تعذر حفظ المراجعة. تحقق من حالة الطلب والصلاحية.',
    invalid: 'أدخل سبباً صالحاً. طلب التعديلات يتطلب تحديد خطوة واحدة على الأقل.',
    loadingError: 'تعذر تحميل الطلبات. تحقق من الاتصال وحاول مرة أخرى.',
    profileError: 'بعض بيانات مقدم الطلب غير متاحة.',
    empty: 'لم يتم إرسال أي طلبات بعد.',
    noPending: 'لا توجد طلبات بانتظار المراجعة.',
    noResults: 'لا توجد طلبات تطابق عوامل التصفية.',
    reset: 'إعادة ضبط عوامل التصفية',
    stepLabels: [
      'اسم المالك',
      'السوق',
      'رقم الهاتف',
      'المدينة',
      'اسم الملعب',
      'الموقع',
      'تفاصيل العنوان',
      'السعر وساعات العمل',
      'الصور والمرافق',
      'المراجعة والإرسال',
    ],
    statusLabels: {
      submitted: 'بانتظار المراجعة',
      changes_requested: 'تعديلات مطلوبة',
      approved: 'مقبول',
      rejected: 'مرفوض',
    },
    marketNames: { IQ: 'العراق', TR: 'تركيا' },
    profileUnavailable: 'تعذر تحميل تفاصيل ملف مقدم الطلب.',
    countUnavailable: '—',
    waitingFilter: 'بانتظار المراجعة',
    changesFilter: 'مطلوب تعديلات',
  },
} as const;
const paymentCopy = {
  en: { title: 'Bank details', holder: 'Account holder', bank: 'Bank', iban: 'IBAN' },
  tr: { title: 'Banka bilgileri', holder: 'Hesap sahibi', bank: 'Banka', iban: 'IBAN' },
  ar: { title: 'البيانات البنكية', holder: 'صاحب الحساب', bank: 'المصرف', iban: 'رقم IBAN' },
} as const;

type Decision = 'approved' | 'changes_requested' | 'rejected';
type ApplicationCopy = {
  [Key in keyof typeof copy.en]: Key extends 'statusLabels'
    ? Record<Status, string>
    : Key extends 'marketNames'
      ? Record<'IQ' | 'TR', string>
      : Key extends 'stepLabels'
        ? readonly string[]
        : string;
};

function Icon({ name }: { name: string }) {
  const paths: Record<string, React.ReactNode> = {
    all: (
      <>
        <rect x="3.5" y="3.5" width="7" height="7" rx="1.5" />
        <rect x="13.5" y="3.5" width="7" height="7" rx="1.5" />
        <rect x="3.5" y="13.5" width="7" height="7" rx="1.5" />
        <rect x="13.5" y="13.5" width="7" height="7" rx="1.5" />
      </>
    ),
    pending: (
      <>
        <circle cx="12" cy="12" r="8.5" />
        <path d="M12 7v5l3.2 2" />
      </>
    ),
    approved: (
      <>
        <path d="m5 12.5 4.2 4.2L19.5 6.8" />
        <path d="M21 12a9 9 0 1 1-2.64-6.36" />
      </>
    ),
    rejected: (
      <>
        <circle cx="12" cy="12" r="9" />
        <path d="m9 9 6 6m0-6-6 6" />
      </>
    ),
    search: (
      <>
        <circle cx="10.8" cy="10.8" r="6.8" />
        <path d="m16 16 5 5" />
      </>
    ),
    refresh: (
      <>
        <path d="M20 7v5h-5M4 17v-5h5" />
        <path d="M5.7 9a7 7 0 0 1 11.8-2L20 12M4 12l2.5 5a7 7 0 0 0 11.8-2" />
      </>
    ),
    pin: (
      <>
        <path d="M20 10c0 5-8 12-8 12S4 15 4 10a8 8 0 1 1 16 0Z" />
        <circle cx="12" cy="10" r="2.5" />
      </>
    ),
    clock: (
      <>
        <circle cx="12" cy="12" r="9" />
        <path d="M12 7v5l3 2" />
      </>
    ),
    chevron: <path d="m8 10 4 4 4-4" />,
    close: <path d="m6 6 12 12M18 6 6 18" />,
    map: (
      <>
        <path d="m3 6 6-3 6 3 6-3v15l-6 3-6-3-6 3z" />
        <path d="M9 3v15m6-12v15" />
      </>
    ),
    field: (
      <>
        <rect x="3" y="4" width="18" height="16" rx="2" />
        <path d="M3 9h18M3 15h18M12 4v5m0 6v5" />
        <circle cx="12" cy="12" r="1.7" />
      </>
    ),
    user: (
      <>
        <circle cx="12" cy="8" r="3.5" />
        <path d="M4 21a8 8 0 0 1 16 0" />
      </>
    ),
    photo: (
      <>
        <rect x="3" y="4" width="18" height="16" rx="2" />
        <circle cx="8.5" cy="9" r="1.5" />
        <path d="m21 15-5-5L5 20" />
      </>
    ),
    bank: (
      <>
        <path d="M3 9h18L12 3 3 9Z" />
        <path d="M5 10v8m4-8v8m6-8v8m4-8v8M3 21h18M2 19h20" />
      </>
    ),
    copy: (
      <>
        <rect x="8" y="8" width="12" height="13" rx="2" />
        <path d="M16 8V5a2 2 0 0 0-2-2H6a2 2 0 0 0-2 2v10a2 2 0 0 0 2 2h2" />
      </>
    ),
    check: <path d="m5 12.5 4.2 4.2L19.5 6.8" />,
    arrow: (
      <>
        <path d="M5 12h14" />
        <path d="m12 5 7 7-7 7" />
      </>
    ),
  };
  return (
    <svg
      aria-hidden="true"
      viewBox="0 0 24 24"
      width={20}
      height={20}
      fill="none"
      stroke="currentColor"
      strokeWidth="1.8"
      strokeLinecap="round"
      strokeLinejoin="round"
    >
      {paths[name] ?? paths.field}
    </svg>
  );
}

function marketName(id: string, t: ApplicationCopy) {
  return id === 'IQ' ? t.marketNames.IQ : t.marketNames.TR;
}

function formatMoney(amount: number, currency: string, locale: Locale) {
  return new Intl.NumberFormat(locale, {
    style: 'currency',
    currency,
    maximumFractionDigits: currency === 'TRY' ? 2 : 0,
  }).format(currency === 'TRY' ? amount / 100 : amount);
}

function groupIban(value: string) {
  const compact = value.replace(/\s+/g, '');
  return compact.match(/.{1,4}/g)?.join(' ') ?? compact;
}

function dateLabel(
  value: string,
  locale: Locale,
  market: string,
  time = false,
) {
  const timeZone = market === 'IQ' ? 'Asia/Baghdad' : 'Europe/Istanbul';
  const date = new Date(value);
  if (time) {
    const datePart = new Intl.DateTimeFormat(locale, { dateStyle: 'medium', timeZone }).format(date);
    const timePart = new Intl.DateTimeFormat(locale, { timeStyle: 'short', timeZone }).format(date);
    const separator = locale === 'en' ? ' at ' : locale === 'ar' ? ' في ' : ' ';
    return `${datePart}${separator}${timePart}`;
  }
  return new Intl.DateTimeFormat(locale, {
    dateStyle: 'medium',
    timeZone,
  }).format(date);
}

function compactDateLabel(value: string, locale: Locale, market: string) {
  return new Intl.DateTimeFormat(locale, {
    month: 'short',
    day: 'numeric',
    timeZone: market === 'IQ' ? 'Asia/Baghdad' : 'Europe/Istanbul',
  }).format(new Date(value));
}

function auditActionLabel(action: string, t: ApplicationCopy) {
  if (action === 'venue.application_submitted') return t.submittedByApplicant;
  if (action === 'venue.application_approved') return t.statusLabels.approved;
  if (action === 'venue.application_rejected') return t.statusLabels.rejected;
  if (action === 'venue.application_changes_requested')
    return t.statusLabels.changes_requested;
  return action;
}

function actorRoleLabel(role: string, t: ApplicationCopy) {
  if (role === 'super_admin') return t.byAdmin;
  if (role === 'customer') return t.byApplicant;
  if (role === 'venue_owner') return t.byOwner;
  return t.bySystem;
}

function SubmitButton({
  decision,
  label,
  className,
}: {
  decision: Decision;
  label: string;
  className: string;
}) {
  const { pending } = useFormStatus();
  return (
    <button
      className={className}
      name="decision"
      value={decision}
      type="submit"
      disabled={pending}
    >
      {pending ? (
        <>
          <span className="admin-applications-spinner" aria-hidden="true" />
          {label}
        </>
      ) : (
        label
      )}
    </button>
  );
}

const reviewRestoreStorageKey = 'saha-admin-application-review';

function ApplicationReviewPrompt({
  app,
  locale,
  t,
  decision,
  onCancel,
}: {
  app: ApplicationRecord;
  locale: Locale;
  t: ApplicationCopy;
  decision: Decision | null;
  onCancel: () => void;
}) {
  if (!decision) return null;
  const promptTitle =
    decision === 'approved'
      ? t.confirmApprove
      : decision === 'rejected'
        ? t.confirmReject
        : t.requestChanges;
  return (
    <section className={styles.reviewPrompt} aria-labelledby="application-decision-title">
      <p className="eyebrow">{t.review}</p>
      <h3 id="application-decision-title">{promptTitle}</h3>
      <p className={styles.reviewSummary}>
        <strong>{app.displayName}</strong>
        <span>{app.applicantName || t.noOwnerName}</span>
      </p>
      <p className={styles.reviewHint}>
        {decision === 'approved'
          ? t.approvalEffect
          : decision === 'rejected'
            ? t.rejectionEffect
            : t.stepChanges}
      </p>
      <form
        className={styles.reviewForm}
        action={reviewVenueApplication}
        onSubmit={() => {
          try {
            window.sessionStorage.setItem(
              reviewRestoreStorageKey,
              JSON.stringify({
                applicationId: app.id,
                decision,
                createdAt: Date.now(),
              }),
            );
          } catch {
            // The review submission remains usable when storage is unavailable.
          }
        }}
      >
        <input type="hidden" name="locale" value={locale} />
        <input type="hidden" name="applicationId" value={app.id} />
        <label className={styles.reviewField}>
          {t.reason}
          <textarea
            name="reason"
            minLength={1}
            maxLength={500}
            required
            autoFocus
          />
        </label>
        {decision === 'changes_requested' && (
          <fieldset className={styles.stepReview}>
            <legend>{t.stepChanges}</legend>
            {t.stepLabels.map((label, index) => (
              <label key={label}>
                <input
                  type="checkbox"
                  name="stepKey"
                  value={
                    [
                      'name',
                      'market',
                      'phone',
                      'city',
                      'field-name',
                      'location',
                      'address',
                      'price-hours',
                      'photos-facilities',
                      'review',
                    ][index]
                  }
                />
                {label}
              </label>
            ))}
          </fieldset>
        )}
        <div className={styles.promptActions}>
          <button type="button" className={styles.cancelButton} onClick={onCancel}>
            {t.cancel}
          </button>
          <SubmitButton
            decision={decision}
            className={`${styles.submitButton} ${decision === 'rejected' ? styles.rejectButton : styles.approveButton}`}
            label={promptTitle}
          />
        </div>
      </form>
    </section>
  );
}

function CopyValueButton({
  value,
  displayValue,
  t,
  label,
  className,
  showValue = false,
}: {
  value: string;
  displayValue?: string;
  t: ApplicationCopy;
  label: string;
  className: string;
  showValue?: boolean;
}) {
  const [copyState, setCopyState] = useState<'idle' | 'copied' | 'failed'>('idle');
  const resetTimer = useRef<ReturnType<typeof setTimeout> | null>(null);
  useEffect(() => () => {
    if (resetTimer.current) clearTimeout(resetTimer.current);
  }, []);

  const copy = async () => {
    if (resetTimer.current) clearTimeout(resetTimer.current);
    try {
      await navigator.clipboard.writeText(value);
      setCopyState('copied');
    } catch {
      setCopyState('failed');
    }
    resetTimer.current = setTimeout(() => setCopyState('idle'), 1200);
  };

  return (
    <button type="button" className={className} onClick={copy} aria-label={copyState === 'idle' ? label : undefined}>
      {showValue && copyState === 'idle' && <bdi dir="ltr">{displayValue ?? value}</bdi>}
      <Icon key={copyState} name={copyState === 'copied' ? 'check' : 'copy'} />
      <span aria-live="polite" className={styles.copyFeedback}>
        {copyState === 'copied' ? t.copied : copyState === 'failed' ? t.copyFailed : ''}
      </span>
    </button>
  );
}

function facilityLabel(key: string, locale: Locale) {
  const groups = venueFacilityGroups as readonly {
    facilities: readonly { key: string; label: Record<Locale, string> }[];
  }[];
  const match = groups.flatMap((group) => group.facilities).find((item) => item.key === key);
  if (match) return match.label[locale];
  return key.replaceAll('_', ' ').replace(/^\p{L}/u, (letter) => letter.toLocaleUpperCase(locale));
}

function PhotoStrip({
  photos,
  title,
  t,
  onOpenGallery,
}: {
  photos: ApplicationRecord['photos'];
  title: string;
  t: ApplicationCopy;
  onOpenGallery: (index: number) => void;
}) {
  return (
    <div className={styles.photos} role="group" aria-label={t.photos}>
      {photos.map((photo, index) => (
        <button
          key={`${photo.url}-${index}`}
          type="button"
          className={styles.photoThumb}
          onClick={() => onOpenGallery(index)}
          aria-label={`${t.photo} ${index + 1}: ${title}`}
        >
          <Image
            src={photo.url}
            alt={`${title} — ${t.photo} ${index + 1}`}
            fill
            sizes="88px"
            unoptimized
          />
        </button>
      ))}
    </div>
  );
}

function ApplicationCard({
  app,
  locale,
  t,
  onDetails,
  onOpenGallery,
}: {
  app: ApplicationRecord;
  locale: Locale;
  t: ApplicationCopy;
  onDetails: () => void;
  onOpenGallery: (index: number) => void;
}) {
  const initials = (app.applicantName || t.noOwnerName)
    .split(/\s+/)
    .slice(0, 2)
    .map((part) => part[0])
    .join('')
    .toLocaleUpperCase(locale);
  const isPending =
    app.status === 'submitted' || app.status === 'changes_requested';
  return (
    <article className="admin-application-card">
      <PhotoCarousel
        photos={app.photos}
        title={app.displayName}
        locale={locale}
        t={t}
        onOpenGallery={onOpenGallery}
      />
      <div className="admin-application-card-topline">
        <span className="status-pill" data-status={app.status}>
          <i aria-hidden="true" />
          {t.statusLabels[app.status]}
        </span>
      </div>
      <div className="admin-application-card-title">
        <p className="eyebrow">
          {marketName(app.marketId, t)}
          <span aria-hidden="true"> · </span>
          {app.cityName || '—'}
          {app.area ? ` · ${app.area}` : ''}
        </p>
        <h2><button className="admin-application-title-action" type="button" onClick={onDetails} aria-label={`${t.viewDetails}: ${app.displayName}`}>{app.displayName}</button></h2>
        <p className="admin-application-address">
          <Icon name="pin" />
          {app.address}
        </p>
      </div>
      <div className="admin-application-owner">
        <span className="admin-application-avatar" aria-hidden="true">
          {initials || '•'}
        </span>
        <span>
          <strong>{app.applicantName || t.noOwnerName}</strong>
          <small>{compactDateLabel(app.createdAt, locale, app.marketId)}</small>
        </span>
      </div>
      <dl className="admin-application-facts">
        <div>
          <dt>{t.price}</dt>
          <dd>{formatMoney(app.hourlyPriceMinor, app.currencyCode, locale)}</dd>
        </div>
        <div>
          <dt>{t.submittedAt}</dt>
          <dd>
            <Icon name="clock" />
            {dateLabel(app.createdAt, locale, app.marketId)}
          </dd>
        </div>
      </dl>
      {app.description && (
        <p className="admin-application-description">{app.description}</p>
      )}
      <div className="admin-application-card-footer">
        <button type="button" className="secondary-button" onClick={onDetails}>
          {t.viewDetails}
          <span aria-hidden="true">→</span>
        </button>
        {isPending && (
          <button
            type="button"
            className="admin-application-review-link"
            onClick={onDetails}
          >
            {t.reviewApplication}
          </button>
        )}
      </div>
    </article>
  );
}

function PhotoCarousel({
  photos,
  title,
  locale,
  t,
  onOpenGallery,
  detail = false,
}: {
  photos: ApplicationRecord['photos'];
  title: string;
  locale: Locale;
  t: ApplicationCopy;
  onOpenGallery: (index: number) => void;
  detail?: boolean;
}) {
  const [index, setIndex] = useState(0);
  const [failed, setFailed] = useState(false);
  const touchStart = useRef<number | null>(null);
  const suppressTouchClickUntil = useRef(0);
  const multiple = photos.length > 1;
  const currentIndex = photos.length ? index % photos.length : 0;

  const move = useCallback(
    (direction: number) => {
      setIndex(
        (current) => (current + direction + photos.length) % photos.length,
      );
      setFailed(false);
    },
    [photos.length],
  );
  const open = (event: React.MouseEvent<HTMLButtonElement>) => {
    event.stopPropagation();
    if (Date.now() < suppressTouchClickUntil.current) {
      event.preventDefault();
      return;
    }
    onOpenGallery(currentIndex);
  };

  return (
    <div
      className={`admin-application-card-cover${detail ? ' is-detail' : ''}`}
      onTouchStart={(event) => {
        touchStart.current = event.touches[0]?.clientX ?? null;
      }}
      onTouchEnd={(event) => {
        if (touchStart.current === null || !multiple) return;
        const delta = event.changedTouches[0]!.clientX - touchStart.current;
        if (Math.abs(delta) > 36) {
          suppressTouchClickUntil.current = Date.now() + 500;
          move(delta < 0 ? 1 : -1);
        }
        touchStart.current = null;
      }}
    >
      {photos.length > 0 && !failed ? (
        <button
          type="button"
          className="admin-application-photo-open"
          onClick={open}
          aria-label={`${t.photo} ${currentIndex + 1}: ${title}`}
        >
          <Image
            key={photos[currentIndex]?.url}
            src={photos[currentIndex]?.url ?? ''}
            alt={`${title} — ${t.photo} ${currentIndex + 1}`}
            fill
            sizes={
              detail
                ? 'min(760px, 90vw)'
                : '(max-width: 700px) 100vw, (max-width: 1199px) 50vw, 33vw'
            }
            style={{ objectFit: detail ? 'contain' : 'cover' }}
            unoptimized
            onError={() => setFailed(true)}
          />
        </button>
      ) : (
        <span
          className="admin-application-photo-placeholder"
          aria-hidden="true"
        >
          <Icon name="field" />
        </span>
      )}
      {multiple && (
        <>
          <button
            type="button"
            className="admin-application-photo-nav is-previous"
            onClick={(event) => {
              event.stopPropagation();
              move(-1);
            }}
            aria-label={t.previousPhoto}
          >
            <Icon name="chevron" />
          </button>
          <button
            type="button"
            className="admin-application-photo-nav is-next"
            onClick={(event) => {
              event.stopPropagation();
              move(1);
            }}
            aria-label={t.nextPhoto}
          >
            <Icon name="chevron" />
          </button>
          <span className="admin-application-photo-counter" aria-live="polite">
            {new Intl.NumberFormat(locale).format(currentIndex + 1)} /{' '}
            {new Intl.NumberFormat(locale).format(photos.length)}
          </span>
          <span className="admin-application-photo-dots" aria-hidden="true">
            {photos.map((photo, dotIndex) => (
              <i
                key={`${photo.url}-${dotIndex}`}
                className={dotIndex === currentIndex ? 'is-active' : ''}
              />
            ))}
          </span>
        </>
      )}
    </div>
  );
}

type GalleryState = {
  photos: ApplicationRecord['photos'];
  title: string;
  index: number;
};

function PhotoGalleryDialog({
  gallery,
  locale,
  t,
  onClose,
}: {
  gallery: GalleryState;
  locale: Locale;
  t: ApplicationCopy;
  onClose: () => void;
}) {
  const [index, setIndex] = useState(gallery.index);
  const [failed, setFailed] = useState(false);
  const touchStart = useRef<number | null>(null);
  const photos = gallery.photos;

  const move = useCallback(
    (direction: number) => {
      setIndex(
        (current) => (current + direction + photos.length) % photos.length,
      );
      setFailed(false);
    },
    [photos.length],
  );

  useEffect(() => {
    const onKeyDown = (event: KeyboardEvent) => {
      if (event.key === 'Escape') onClose();
      if (photos.length > 1 && event.key === 'ArrowLeft') move(1);
      if (photos.length > 1 && event.key === 'ArrowRight') move(-1);
    };
    window.addEventListener('keydown', onKeyDown);
    return () => window.removeEventListener('keydown', onKeyDown);
  }, [move, onClose, photos.length]);

  return (
    <div
      className="admin-photo-gallery-backdrop"
      onMouseDown={(event) => {
        if (event.target === event.currentTarget) onClose();
      }}
    >
      <section
        className="admin-photo-gallery"
        role="dialog"
        aria-modal="true"
        aria-label={`${t.photos}: ${gallery.title}`}
        onTouchStart={(event) => {
          touchStart.current = event.touches[0]?.clientX ?? null;
        }}
        onTouchEnd={(event) => {
          if (touchStart.current === null || photos.length < 2) return;
          const delta = event.changedTouches[0]!.clientX - touchStart.current;
          if (Math.abs(delta) > 36) move(delta < 0 ? 1 : -1);
          touchStart.current = null;
        }}
      >
        <header>
          <strong>{gallery.title}</strong>
          <button type="button" onClick={onClose} aria-label={t.closeGallery}>
            <Icon name="close" />
          </button>
        </header>
        <div className="admin-photo-gallery-stage">
          {failed ? (
            <span
              className="admin-application-photo-placeholder"
              aria-hidden="true"
            >
              <Icon name="field" />
            </span>
          ) : (
            <Image
              key={photos[index]?.url}
              src={photos[index]?.url ?? ''}
              alt={`${gallery.title} — ${t.photo} ${index + 1}`}
              fill
              sizes="100vw"
              style={{ objectFit: 'contain' }}
              unoptimized
              onError={() => setFailed(true)}
            />
          )}
        </div>
        {photos.length > 1 && (
          <>
            <button
              type="button"
              className="admin-photo-gallery-nav is-previous"
              onClick={() => move(-1)}
              aria-label={t.previousPhoto}
            >
              <Icon name="chevron" />
            </button>
            <button
              type="button"
              className="admin-photo-gallery-nav is-next"
              onClick={() => move(1)}
              aria-label={t.nextPhoto}
            >
              <Icon name="chevron" />
            </button>
            <p className="admin-photo-gallery-count" aria-live="polite">
              {new Intl.NumberFormat(locale).format(index + 1)} /{' '}
              {new Intl.NumberFormat(locale).format(photos.length)}
            </p>
          </>
        )}
      </section>
    </div>
  );
}

function ApplicationDetailsDrawer({
  app,
  locale,
  t,
  auditEventsUnavailable,
  isApproved,
  decision,
  onDecisionChange,
  onOpenGallery,
  onClose,
}: {
  app: ApplicationRecord;
  locale: Locale;
  t: ApplicationCopy;
  auditEventsUnavailable: boolean;
  isApproved: boolean;
  decision: Decision | null;
  onDecisionChange: (decision: Decision | null) => void;
  onOpenGallery: (index: number) => void;
  onClose: () => void;
}) {
  const canReview = app.status === 'submitted' || app.status === 'changes_requested';
  const payment = app.paymentDetails;
  const normalizedArea = app.area.trim().toLocaleLowerCase(locale);
  const normalizedCity = app.cityName.trim().toLocaleLowerCase(locale);
  const showArea = Boolean(normalizedArea && normalizedArea !== normalizedCity);
  const operatingHours = app.openingHours?.opens && app.openingHours?.closes
    ? `${app.openingHours.opens} – ${app.openingHours.closes}`
    : null;
  const mapHref = `https://www.openstreetmap.org/search?query=${encodeURIComponent(`${app.address}, ${app.cityName}, ${marketName(app.marketId, t)}`)}`;
  const timelineEvents = app.auditEvents.map((event) => ({
    id: String(event.id),
    title: auditActionLabel(event.action, t),
    actor: actorRoleLabel(event.actorRole, t),
    showActor: event.action !== 'venue.application_submitted',
    createdAt: event.createdAt,
    reason: event.action === 'venue.application_submitted' ? '' : event.reason.trim(),
  }));
  const reviewReason = app.reviewReason.trim();
  const duplicateReviewReason = Boolean(reviewReason && timelineEvents.some((event) => event.reason === reviewReason));
  if (reviewReason && !duplicateReviewReason && timelineEvents.length > 0) {
    const lastEvent = timelineEvents[timelineEvents.length - 1];
    if (!lastEvent.reason) lastEvent.reason = reviewReason;
    else timelineEvents.push({
      id: 'current-review-note',
      title: t.reviewReason,
      actor: t.byAdmin,
      showActor: true,
      createdAt: app.reviewedAt || lastEvent.createdAt,
      reason: reviewReason,
    });
  }
  const viewVenueLabel = t.viewAssociatedVenue;

  return (
    <div className={styles.backdrop} onMouseDown={(event) => {
      if (event.target === event.currentTarget) onClose();
    }}>
      <aside
        className={styles.panel}
        role="dialog"
        aria-modal="true"
        aria-labelledby="application-detail-title"
        dir={locale === 'ar' ? 'rtl' : 'ltr'}
      >
        <header className={styles.header}>
          <div className={styles.headerTop}>
            <p className={styles.eyebrow}>{t.details}</p>
            <button type="button" className={styles.closeButton} aria-label={t.close} onClick={onClose}>
              <Icon name="close" />
            </button>
          </div>
          <div className={styles.hero}>
            <span className={styles.heroIcon} aria-hidden="true"><Icon name="field" /></span>
            <div className={styles.heroContent}>
              <h2 id="application-detail-title">{app.displayName}</h2>
              <p className={styles.heroMeta}>
                {marketName(app.marketId, t)}<span aria-hidden="true"> · </span>{app.cityName}
                <span className={styles.statusText} data-status={app.status}>
                  <i aria-hidden="true" />{t.statusLabels[app.status]}
                </span>
              </p>
            </div>
          </div>
        </header>

        <div className={styles.scrollArea}>
          {isApproved ? (
            <section className={styles.approvalState} role="status" aria-live="polite">
              <span className={styles.approvalBadge} aria-hidden="true">
                <svg viewBox="0 0 48 48" fill="none">
                  <path d="m13 24 8 8 15-17" />
                </svg>
              </span>
              <h3>{t.approvalSuccessTitle}</h3>
              <p>{t.approvalSuccessBody.replace('{venue}', app.displayName)}</p>
            </section>
          ) : (
            <>
              <section className={styles.card} aria-labelledby="application-venue-heading">
                <h3 id="application-venue-heading" className={styles.cardHeading}>
                  <span className={styles.headingIcon}><Icon name="pin" /></span>
                  {t.venueOverview}
                </h3>
                <dl className={styles.detailsGrid}>
                  <div><dt>{t.address}</dt><dd>{app.address}</dd></div>
                  {showArea && <div><dt>{t.area}</dt><dd>{app.area}</dd></div>}
                  <div><dt>{t.hourlyPrice}</dt><dd>{formatMoney(app.hourlyPriceMinor, app.currencyCode, locale)}</dd></div>
                  {operatingHours && (
                    <div><dt>{t.operatingHours}</dt><dd><bdi dir="ltr">{operatingHours}</bdi></dd></div>
                  )}
                  {app.description && <div className={styles.wideRow}><dt>{t.description}</dt><dd>{app.description}</dd></div>}
                </dl>
                <a className={styles.mapLink} href={mapHref} target="_blank" rel="noreferrer">
                  <Icon name="map" />{t.openMap}
                </a>
                {app.facilities.length > 0 && (
                  <div className={styles.facilities}>
                    <h4>{t.facilities}</h4>
                    <ul>{app.facilities.map((facility) => <li key={facility}>{facilityLabel(facility, locale)}</li>)}</ul>
                  </div>
                )}
                {app.photos.length > 0 && (
                  <div className={styles.photoGroup}>
                    <span className={styles.photosLabel}>{t.photos}</span>
                    <PhotoStrip
                      photos={app.photos}
                      title={app.displayName}
                      t={t}
                      onOpenGallery={onOpenGallery}
                    />
                  </div>
                )}
              </section>

              <section className={styles.card} aria-labelledby="application-bank-heading">
                <h3 id="application-bank-heading" className={styles.cardHeading}>
                  <span className={styles.headingIcon}><Icon name="bank" /></span>
                  {paymentCopy[locale].title}
                </h3>
                {payment ? (
                  <>
                    <dl className={styles.detailsGrid}>
                      <div><dt>{paymentCopy[locale].holder}</dt><dd>{payment.accountHolderName}</dd></div>
                      <div><dt>{paymentCopy[locale].bank}</dt><dd>{payment.bankName}</dd></div>
                    </dl>
                    <div className={styles.ibanRow}>
                      <span className={styles.fieldLabel}>{paymentCopy[locale].iban}</span>
                      <CopyValueButton
                        value={payment.iban}
                        displayValue={groupIban(payment.iban)}
                        t={t}
                        label={t.copyIban}
                        className={styles.copyButton}
                        showValue
                      />
                    </div>
                  </>
                ) : (
                  <div className={styles.emptyPayment}>
                    <span className={styles.emptyBankIcon} aria-hidden="true"><Icon name="bank" /></span>
                    <p>{t.paymentUnavailable}</p>
                  </div>
                )}
              </section>

              <section className={styles.card} aria-labelledby="application-owner-heading">
                <h3 id="application-owner-heading" className={styles.cardHeading}>
                  <span className={styles.headingIcon}><Icon name="user" /></span>
                  {t.ownerInformation}
                </h3>
                <div className={styles.ownerDetails}>
                  <span className={styles.ownerAvatar} aria-hidden="true">
                    {(app.applicantName.trim()[0] || t.noOwnerName[0]).toLocaleUpperCase(locale)}
                  </span>
                  <div className={styles.ownerIdentity}>
                    <strong>{app.applicantName || t.noOwnerName}</strong>
                    <div className={styles.ownerPhone}>
                      <bdi dir="ltr">{app.applicantPhone || t.phoneUnavailable}</bdi>
                      {app.applicantPhone && (
                        <CopyValueButton value={app.applicantPhone} t={t} label={t.copyPhone} className={styles.phoneCopyButton} />
                      )}
                    </div>
                  </div>
                </div>
              </section>

              <section className={styles.card} aria-labelledby="application-timeline-heading">
                <h3 id="application-timeline-heading" className={styles.cardHeading}>
                  <span className={styles.headingIcon}><Icon name="clock" /></span>
                  {t.timeline}
                </h3>
                <ol className={styles.timeline}>
                  {timelineEvents.length > 0 ? timelineEvents.map((event) => (
                    <li key={event.id}>
                      <span className={styles.timelineDot} />
                      <div>
                        <strong>{event.title}</strong>
                        <small>
                          {event.showActor && <>{event.actor}<span aria-hidden="true"> · </span></>}
                          <time>{dateLabel(event.createdAt, locale, app.marketId, true)}</time>
                        </small>
                        {event.reason && <p className={styles.timelineNote}>{event.reason}</p>}
                      </div>
                    </li>
                  )) : (
                    <li>
                      <span className={styles.timelineDot} />
                      <div>
                        <strong>{t.submittedByApplicant}</strong>
                        <small><time>{dateLabel(app.createdAt, locale, app.marketId, true)}</time></small>
                        {reviewReason && <p className={styles.timelineNote}>{reviewReason}</p>}
                      </div>
                    </li>
                  )}
                </ol>
                {auditEventsUnavailable && <p className={styles.inlineNote} role="status">{t.historyUnavailable}</p>}
                {app.reviewedStepKeys.length > 0 && (
                  <p className={styles.timelineNote}>
                    <strong>{t.requestedSteps}: </strong>
                    {app.reviewedStepKeys.map((key) => {
                      const keys = ['name', 'market', 'phone', 'city', 'field-name', 'location', 'address', 'price-hours', 'photos-facilities', 'review'];
                      const index = keys.indexOf(key);
                      return index >= 0 ? t.stepLabels[index] : '';
                    }).filter(Boolean).join(', ')}
                  </p>
                )}
              </section>

              {canReview && (
                <ApplicationReviewPrompt
                  app={app}
                  locale={locale}
                  t={t}
                  decision={decision}
                  onCancel={() => onDecisionChange(null)}
                />
              )}
            </>
          )}
        </div>

        {canReview && !isApproved && (
          <footer className={styles.decisionBar} aria-label={t.review}>
            <button type="button" className={styles.rejectAction} onClick={() => onDecisionChange('rejected')}>
              <Icon name="rejected" />{t.drawerReject}
            </button>
            <button type="button" className={styles.changesAction} onClick={() => onDecisionChange('changes_requested')}>
              <Icon name="refresh" />{t.drawerNeedsChanges}
            </button>
            <button type="button" className={styles.approveAction} onClick={() => onDecisionChange('approved')}>
              <Icon name="check" />{t.drawerApprove}
            </button>
          </footer>
        )}
        {!canReview && !isApproved && app.venueId && (
          <footer className={styles.decidedBar}>
            <Link className={styles.venueLink} href={`/${locale}/admin/venues/${app.venueId}`}>
              {viewVenueLabel}<span className={styles.venueArrow} aria-hidden="true"><Icon name="arrow" /></span>
            </Link>
          </footer>
        )}
      </aside>
    </div>
  );
}

export default function ApplicationsWorkspace(props: Props) {
  const {
    locale,
    applications,
    result,
    failed,
    applicantProfilesUnavailable,
    auditEventsUnavailable,
    total,
  } = props;
  const t: ApplicationCopy = { ...copy.en, ...copy[locale] };
  const overlayRoot =
    typeof document === 'undefined'
      ? null
      : document.querySelector('.admin-v2') ?? document.body;
  const [search, setSearch] = useState('');
  const [status, setStatus] = useState<Status | ''>('');
  const [market, setMarket] = useState('');
  const [city, setCity] = useState('');
  const [sort, setSort] = useState<'newest' | 'oldest'>('newest');
  const [active, setActive] = useState<ApplicationRecord | null>(null);
  const [reviewDecision, setReviewDecision] = useState<Decision | null>(null);
  const [approvedApplicationId, setApprovedApplicationId] = useState<string | null>(null);
  const [gallery, setGallery] = useState<GalleryState | null>(null);
  const closeGallery = useCallback(() => setGallery(null), []);
  const closeDetails = useCallback(() => {
    setActive(null);
    setReviewDecision(null);
    setApprovedApplicationId(null);
  }, []);
  const filtersActive = Boolean(
    search || status || market || city || sort !== 'newest',
  );
  const cityOptions = useMemo(() => {
    const unique = new Map<string, string>();
    applications
      .filter((app) => !market || app.marketId === market)
      .forEach((app) => unique.set(app.cityId, app.cityName));
    return [...unique].sort((a, b) => a[1].localeCompare(b[1], locale));
  }, [applications, market, locale]);

  const filtered = useMemo(() => {
    const term = search.trim().toLocaleLowerCase(locale);
    return applications
      .filter((app) => {
        const matchesSearch =
          !term ||
          [
            app.displayName,
            app.applicantName,
            app.applicantPhone,
            app.cityName,
            app.address,
            app.area,
            app.id,
          ].some((value) => value.toLocaleLowerCase(locale).includes(term));
        return (
          matchesSearch &&
          (!status || app.status === status) &&
          (!market || app.marketId === market) &&
          (!city || app.cityId === city)
        );
      })
      .sort(
        (a, b) =>
          (sort === 'newest' ? 1 : -1) *
          (Date.parse(a.createdAt) - Date.parse(b.createdAt)),
      );
  }, [applications, search, status, market, city, sort, locale]);

  useEffect(() => {
    if (!active || gallery) return;
    const onKeyDown = (event: KeyboardEvent) => {
      if (event.key === 'Escape') closeDetails();
    };
    window.addEventListener('keydown', onKeyDown);
    return () => window.removeEventListener('keydown', onKeyDown);
  }, [active, gallery, closeDetails]);

  useEffect(() => {
    if (result !== 'saved' && result !== 'error') return;
    let pending: { applicationId?: unknown; decision?: unknown; createdAt?: unknown };
    try {
      const serialized = window.sessionStorage.getItem(reviewRestoreStorageKey);
      if (!serialized) return;
      pending = JSON.parse(serialized) as typeof pending;
      if (result === 'error') {
        window.sessionStorage.removeItem(reviewRestoreStorageKey);
        return;
      }
    } catch {
      return;
    }

    const validDecision =
      pending.decision === 'approved' ||
      pending.decision === 'changes_requested' ||
      pending.decision === 'rejected';
    const fresh =
      typeof pending.applicationId === 'string'
        ? applications.find((application) => application.id === pending.applicationId)
        : undefined;
    const expectedStatus =
      pending.decision === 'approved'
        ? 'approved'
        : pending.decision === 'rejected'
          ? 'rejected'
          : 'changes_requested';
    const recent =
      typeof pending.createdAt === 'number' &&
      Date.now() - pending.createdAt < 10 * 60 * 1000;

    try {
      window.sessionStorage.removeItem(reviewRestoreStorageKey);
    } catch {
      // Ignore storage cleanup failures; the server result still renders normally.
    }
    if (!validDecision || !recent || !fresh || fresh.status !== expectedStatus) return;
    const frame = window.requestAnimationFrame(() => {
      setActive(fresh);
      setReviewDecision(null);
      setApprovedApplicationId(pending.decision === 'approved' ? fresh.id : null);
    });
    return () => window.cancelAnimationFrame(frame);
  }, [applications, result]);

  const clearFilters = () => {
    setSearch('');
    setStatus('');
    setMarket('');
    setCity('');
    setSort('newest');
  };
  const showNoData = applications.length === 0;
  const emptyMessage = showNoData
    ? status === 'submitted' || status === 'changes_requested'
      ? t.noPending
      : t.empty
    : t.noResults;

  return (
    <main
      className="shell admin-applications"
      dir={locale === 'ar' ? 'rtl' : 'ltr'}
    >

      {result === 'saved' && (
        <p className="admin-applications-feedback is-success" role="status">
          {t.saved}
        </p>
      )}
      {result === 'error' && (
        <p className="admin-applications-feedback is-error" role="alert">
          {t.error}
        </p>
      )}
      {result === 'invalid' && (
        <p className="admin-applications-feedback is-error" role="alert">
          {t.invalid}
        </p>
      )}
      {applicantProfilesUnavailable && (
        <p className="admin-applications-inline-note" role="status">
          {t.profileError}
        </p>
      )}

      <section className="admin-workspace-tabs admin-application-status-tabs" aria-label={t.status} role="tablist">
        {[
          { key: '', label: t.all },
          { key: 'submitted', label: t.waitingFilter },
          { key: 'changes_requested', label: t.changesFilter },
          { key: 'approved', label: t.statusLabels.approved },
          { key: 'rejected', label: t.statusLabels.rejected },
        ].map((choice) => (
          <button
            key={choice.key || 'all'}
            type="button"
            className={`admin-app-chip${status === choice.key ? ' is-active' : ''}`}
            onClick={() => setStatus(choice.key as Status | '')}
            aria-pressed={status === choice.key}
          >
            {choice.label}
          </button>
        ))}
      </section>

      <section className="admin-applications-toolbar" aria-label={t.search}>
        <label className="admin-applications-search">
          <Icon name="search" />
          <span className="sr-only">{t.search}</span>
          <input
            value={search}
            onChange={(event) => setSearch(event.target.value)}
            placeholder={t.searchHint}
          />
        </label>
        <label className="admin-applications-filter">
          <span>{t.status}</span>
          <select
            value={status}
            onChange={(event) => setStatus(event.target.value as Status | '')}
          >
            <option value="">{t.all}</option>
            {(
              [
                'submitted',
                'changes_requested',
                'approved',
                'rejected',
              ] as Status[]
            ).map((value) => (
              <option key={value} value={value}>
                {t.statusLabels[value]}
              </option>
            ))}
          </select>
        </label>
        <label className="admin-applications-filter">
          <span>{t.market}</span>
          <select
            value={market}
            onChange={(event) => {
              setMarket(event.target.value);
              setCity('');
            }}
          >
            <option value="">{t.allMarkets}</option>
            <option value="IQ">{t.marketNames.IQ}</option>
            <option value="TR">{t.marketNames.TR}</option>
          </select>
        </label>
        <label className="admin-applications-filter">
          <span>{t.city}</span>
          <select
            value={city}
            onChange={(event) => setCity(event.target.value)}
          >
            <option value="">{t.allCities}</option>
            {cityOptions.map(([id, name]) => (
              <option key={id} value={id}>
                {name}
              </option>
            ))}
          </select>
        </label>
        <label className="admin-applications-filter">
          <span>{t.sort}</span>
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
        {filtersActive && (
          <button
            type="button"
            className="admin-applications-clear"
            onClick={clearFilters}
          >
            {t.clear}
          </button>
        )}
      </section>

      <div className="admin-applications-results-row">
        <p>
          <strong>{filtered.length}</strong> {t.results}
          {total !== null && applications.length < total ? (
            <span>
              {' '}
              · {applications.length}{' '}
              {locale === 'ar'
                ? 'محمّلة من'
                : locale === 'tr'
                  ? 'yüklenen /'
                  : 'loaded of'}{' '}
              {total}
            </span>
          ) : null}
        </p>
      </div>

      {failed ? (
        <section className="admin-applications-state" role="alert">
          <span className="admin-applications-state-icon">
            <Icon name="refresh" />
          </span>
          <h2>{t.loadingError}</h2>
          <button
            type="button"
            className="secondary-button"
            onClick={() => window.location.reload()}
          >
            {t.refresh}
          </button>
        </section>
      ) : filtered.length ? (
        <div className="admin-applications-list">
          {filtered.map((app) => (
            <ApplicationCard
              key={app.id}
              app={app}
              locale={locale}
              t={t}
              onDetails={() => setActive(app)}
              onOpenGallery={(index) =>
                setGallery({
                  photos: app.photos,
                  title: app.displayName,
                  index,
                })
              }
            />
          ))}
        </div>
      ) : (
        <section className="admin-applications-state">
          <span className="admin-applications-state-icon">
            <Icon name={showNoData ? 'field' : 'search'} />
          </span>
          <h2>{emptyMessage}</h2>
          {filtersActive && (
            <button
              type="button"
              className="secondary-button"
              onClick={clearFilters}
            >
              {t.reset}
            </button>
          )}
        </section>
      )}

      {active && overlayRoot && createPortal(
        <ApplicationDetailsDrawer
          app={active}
          locale={locale}
          t={t}
          auditEventsUnavailable={auditEventsUnavailable}
          isApproved={approvedApplicationId === active.id}
          decision={reviewDecision}
          onDecisionChange={setReviewDecision}
          onOpenGallery={(index) => setGallery({
            photos: active.photos,
            title: active.displayName,
            index,
          })}
          onClose={closeDetails}
        />,
        overlayRoot,
      )}

      {gallery && overlayRoot && createPortal(
        <PhotoGalleryDialog
          gallery={gallery}
          locale={locale}
          t={t}
          onClose={closeGallery}
        />,
        overlayRoot,
      )}
    </main>
  );
}
