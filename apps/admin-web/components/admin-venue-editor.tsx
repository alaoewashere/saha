'use client';

import { useActionState, useEffect, useMemo, useRef, useState } from 'react';
import Image from 'next/image';
import { useRouter } from 'next/navigation';
import 'maplibre-gl/dist/maplibre-gl.css';
import { venueFacilityGroups, type Locale } from '@saha/localization';
import { createSupabaseBrowserClient } from '../lib/supabase/browser';

type VenueActionState = { result: string | null; venueId?: string };
type VenueAction = (state: VenueActionState, formData: FormData) => Promise<VenueActionState>;
type Point = { lat: number; lng: number };
type HoursDay = {
  weekday: number;
  is_closed: boolean;
  is_24_hours: boolean;
  opens_at: string;
  closes_at: string;
};
type MarketOption = { id: string };
type CityOption = { id: string; marketId: string; name: string };
type PhotoOption = { url?: string | null; path?: string | null; label?: string };

const days: Record<Locale, string[]> = {
  en: ['Sunday', 'Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday'],
  tr: ['Pazar', 'Pazartesi', 'Salı', 'Çarşamba', 'Perşembe', 'Cuma', 'Cumartesi'],
  ar: ['الأحد', 'الاثنين', 'الثلاثاء', 'الأربعاء', 'الخميس', 'الجمعة', 'السبت'],
};

const copy = {
  en: {
    basics: 'Field details', basicsHint: 'One listing represents one bookable football field.', market: 'Country / market', city: 'City', fieldName: 'Field name', area: 'Area or neighborhood', address: 'Street address and nearby landmark', description: 'A short description', contact: 'Contact phone', hourlyPrice: 'Hourly price', currencyHint: (market: string) => `Enter the amount in ${market === 'TR' ? 'TRY' : 'IQD'}${market === 'TR' ? ' (up to 2 decimal places)' : ''}.`,
    location: 'Location', locationHint: 'Tap the map to place the pin, or drag it to the entrance.', latitude: 'Latitude', longitude: 'Longitude', mapLoading: 'Loading map…', mapError: 'The map could not load. You can still enter coordinates below.', mapRetry: 'Retry map', mapAttribution: 'Map attribution', chooseMarket: 'Choose a market', chooseCity: 'Choose a city', iraq: 'Iraq · IQD', turkey: 'Türkiye · TRY',
    facilities: 'Facilities', facilitiesHint: 'Select everything available at this field.', selected: (count: number) => `${count} selected`,
    photos: 'Photos', photosHint: 'Choose photos from this device. Maximum 10 files; JPG, PNG or WebP, up to 10 MB each.', choosePhotos: 'Choose photos', uploadingPhotos: 'Uploading photos…', noPhotos: 'No photos selected yet.', removePhoto: 'Remove photo', uploadFailed: 'A photo could not be uploaded. Check the file and try again.', privatePhotoNote: 'Uploaded files stay private until the approved media validation and publication flow is configured.',
    hours: 'Opening hours', hoursHint: 'Set the actual hours customers can book. Days start closed until you switch them on.', closed: 'Closed', openDay: 'Open', allDay: '24 hours', opens: 'Opens', closes: 'Closes',
    create: 'Create draft field', save: 'Save field details', savingNote: 'Saving as a draft does not put the field in the customer app.', back: 'Back to venues', required: 'Required',
  },
  tr: {
    basics: 'Saha bilgileri', basicsHint: 'Her ilan, rezerve edilebilen tek bir futbol sahasını temsil eder.', market: 'Ülke / pazar', city: 'Şehir', fieldName: 'Saha adı', area: 'Bölge veya mahalle', address: 'Sokak adresi ve yakınındaki yer', description: 'Kısa açıklama', contact: 'İletişim telefonu', hourlyPrice: 'Saatlik fiyat', currencyHint: (market: string) => `Tutarı ${market === 'TR' ? 'TRY cinsinden (en fazla 2 ondalık basamakla)' : 'IQD cinsinden'} girin.`,
    location: 'Konum', locationHint: 'Haritaya dokunup pini yerleştirin veya girişe sürükleyin.', latitude: 'Enlem', longitude: 'Boylam', mapLoading: 'Harita yükleniyor…', mapError: 'Harita yüklenemedi. Koordinatları yine de girebilirsiniz.', mapRetry: 'Haritayı yeniden dene', mapAttribution: 'Harita kaynakları', chooseMarket: 'Pazar seçin', chooseCity: 'Şehir seçin', iraq: 'Irak · IQD', turkey: 'Türkiye · TRY',
    facilities: 'Olanaklar', facilitiesHint: 'Bu sahada bulunan tüm olanakları seçin.', selected: (count: number) => `${count} seçildi`,
    photos: 'Fotoğraflar', photosHint: 'Bu cihazdan fotoğraf seçin. En fazla 10 dosya; JPG, PNG veya WebP, dosya başına en çok 10 MB.', choosePhotos: 'Fotoğraf seç', uploadingPhotos: 'Fotoğraflar yükleniyor…', noPhotos: 'Henüz fotoğraf seçilmedi.', removePhoto: 'Fotoğrafı kaldır', uploadFailed: 'Bir fotoğraf yüklenemedi. Dosyayı kontrol edip yeniden deneyin.', privatePhotoNote: 'Yüklenen dosyalar, onaylı medya doğrulama ve yayın akışı kurulana kadar gizli kalır.',
    hours: 'Çalışma saatleri', hoursHint: 'Müşterilerin rezervasyon yapabileceği gerçek saatleri girin. Günleri açana kadar kapalıdır.', closed: 'Kapalı', openDay: 'Açık', allDay: '24 saat', opens: 'Açılış', closes: 'Kapanış',
    create: 'Taslak saha oluştur', save: 'Saha bilgilerini kaydet', savingNote: 'Taslak oluşturmak sahayı müşteri uygulamasında yayınlamaz.', back: 'Sahalara dön', required: 'Zorunlu',
  },
  ar: {
    basics: 'تفاصيل الملعب', basicsHint: 'يمثل كل إعلان ملعب كرة قدم واحدًا قابلًا للحجز.', market: 'البلد / السوق', city: 'المدينة', fieldName: 'اسم الملعب', area: 'المنطقة أو الحي', address: 'عنوان الشارع ومعلم قريب', description: 'وصف قصير', contact: 'هاتف التواصل', hourlyPrice: 'السعر للساعة', currencyHint: (market: string) => `أدخل المبلغ بعملة ${market === 'TR' ? 'الليرة التركية TRY (حتى منزلتين عشريتين)' : 'الدينار العراقي IQD'}.`,
    location: 'الموقع', locationHint: 'انقر على الخريطة لوضع الدبوس أو اسحبه إلى المدخل.', latitude: 'خط العرض', longitude: 'خط الطول', mapLoading: 'جارٍ تحميل الخريطة…', mapError: 'تعذر تحميل الخريطة. يمكنك إدخال الإحداثيات أدناه.', mapRetry: 'إعادة تحميل الخريطة', mapAttribution: 'مصادر الخريطة', chooseMarket: 'اختر السوق', chooseCity: 'اختر المدينة', iraq: 'العراق · IQD', turkey: 'تركيا · TRY',
    facilities: 'المرافق', facilitiesHint: 'اختر كل ما يتوفر في هذا الملعب.', selected: (count: number) => `${count} محدد`,
    photos: 'الصور', photosHint: 'اختر الصور من هذا الجهاز. الحد الأقصى 10 ملفات؛ JPG أو PNG أو WebP، حتى 10 ميغابايت لكل ملف.', choosePhotos: 'اختر الصور', uploadingPhotos: 'جارٍ رفع الصور…', noPhotos: 'لم يتم اختيار صور بعد.', removePhoto: 'إزالة الصورة', uploadFailed: 'تعذر رفع إحدى الصور. تحقق من الملف وحاول مجددًا.', privatePhotoNote: 'تبقى الملفات المرفوعة خاصة حتى إعداد التحقق من الوسائط والنشر المعتمد.',
    hours: 'ساعات العمل', hoursHint: 'حدد الساعات الفعلية المتاحة للحجز. تبدأ الأيام مغلقة حتى تفعيلها.', closed: 'مغلق', openDay: 'مفتوح', allDay: '24 ساعة', opens: 'يفتح', closes: 'يغلق',
    create: 'إنشاء ملعب كمسودة', save: 'حفظ تفاصيل الملعب', savingNote: 'إنشاء المسودة لا ينشر الملعب في تطبيق العملاء.', back: 'العودة إلى الملاعب', required: 'مطلوب',
  },
} as const;

const studio = {
  en: {
    addHeading: 'Let’s add your field.', editHeading: 'A better field starts here.',
    addIntro: 'A few clear details help players find the right field.', editIntro: 'Update what has changed. Review, then save.',
    steps: ['The basics', 'Location', 'Facilities', 'Photos', 'Hours', 'Review'],
    stepTitles: ['Tell us about your field', 'Pin the field entrance', 'Make the match more comfortable', 'Give players a first look', 'Set when players can book', 'Everything looking good?'],
    stepHints: ['A few essentials to get your listing started.', 'Tap the map to place the pin, or drag it to the entrance.', 'Choose everything available at this field.', 'Bright, clear photos help players choose your field.', 'Set your usual opening hours for each day.', 'Take a moment to check your field before saving.'],
    continue: 'Continue', back: 'Back', saveLater: 'Save for later', save: 'Save changes', saving: 'Saving…',
    mapTitle: 'Pin the field entrance', mapHint: 'Tap the map to place the pin, or drag it to the entrance.', noLocation: 'No location selected yet.', coordinates: (lat: number, lng: number) => `${lat.toFixed(6)}, ${lng.toFixed(6)}`,
    manual: 'Edit coordinates manually', copySunday: 'Copy Sunday to all days', overnight: 'An earlier closing time means the field closes the next day.',
    dropTitle: 'Add photos of your field', dropHint: 'Choose from your device, or drag your photos here.', photoLimits: 'JPG, PNG or WebP · up to 10 MB each · 10 photos maximum', cover: 'Cover photo', makeCover: 'Make cover', remove: 'Remove',
    review: ['The basics', 'Location', 'Facilities', 'Photos', 'Opening hours'], edit: 'Edit', nextDay: ' (next day)',
    draft: 'Draft · not visible to players', published: 'Published · visible to players', pending: 'Pending review', suspended: 'Suspended',
    draftNote: 'This field will stay a private draft. Players won’t see it yet.', liveNote: 'Changes will update the live field shown to players after saving.',
    saved: 'Changes saved.', invalid: 'Check the highlighted fields and try again.', error: 'Your changes could not be saved. Your entries are still here; please retry.',
    locationInvalid: 'Enter a latitude from −90 to 90 and a longitude from −180 to 180.',
    cityRequired: 'Choose a city.', nameRequired: 'Enter a field name.', priceRequired: 'Enter an hourly price.', addressRequired: 'Enter a street address.',
    addressPreview: 'Address and selected location', noFacilities: 'No facilities selected yet.', noPhotos: 'No photos added yet.', noHours: 'Hours not set yet.',
    selected: (count: number) => `${count} facilities selected · tap a card to select or remove it`, photoSuccess: 'Photos added. Your first photo is the cover.', uploadError: 'A photo could not be uploaded. Check the file and try again.',
    currency: (market: string) => market === 'TR' ? 'TRY' : 'IQD', status: (status: string) => status === 'published' ? 'Published · visible to players' : status === 'pending_review' ? 'Pending review' : status === 'suspended' ? 'Suspended' : status === 'archived' ? 'Archived' : 'Draft · not visible to players',
  },
  tr: {
    addHeading: 'Sahanızı ekleyin.', editHeading: 'Daha iyi bir saha burada başlar.', addIntro: 'Doğru sahayı bulmaları için birkaç açık bilgi yeterli.', editIntro: 'Değişen bilgileri güncelleyin. Kontrol edip kaydedin.',
    steps: ['Temel bilgiler', 'Konum', 'Olanaklar', 'Fotoğraflar', 'Saatler', 'Kontrol'],
    stepTitles: ['Sahanızı tanıtın', 'Saha girişini işaretleyin', 'Maçı daha rahat hale getirin', 'Oyunculara sahayı gösterin', 'Rezervasyon saatlerini belirleyin', 'Her şey hazır mı?'],
    stepHints: ['İlanınızı başlatmak için birkaç temel bilgi.', 'Haritaya dokunup pini yerleştirin veya girişe sürükleyin.', 'Bu sahada bulunan tüm olanakları seçin.', 'Net fotoğraflar oyuncuların saha seçmesine yardımcı olur.', 'Her gün için olağan çalışma saatlerinizi belirleyin.', 'Kaydetmeden önce saha bilgilerini kontrol edin.'],
    continue: 'Devam et', back: 'Geri', saveLater: 'Daha sonra kaydet', save: 'Değişiklikleri kaydet', saving: 'Kaydediliyor…',
    mapTitle: 'Saha girişini işaretleyin', mapHint: 'Haritaya dokunup pini yerleştirin veya girişe sürükleyin.', noLocation: 'Henüz konum seçilmedi.', coordinates: (lat: number, lng: number) => `${lat.toFixed(6)}, ${lng.toFixed(6)}`,
    manual: 'Koordinatları elle düzenle', copySunday: 'Pazar gününü tüm günlere kopyala', overnight: 'Daha erken kapanış saati, sahanın ertesi gün kapandığı anlamına gelir.',
    dropTitle: 'Sahanızın fotoğraflarını ekleyin', dropHint: 'Cihazınızdan seçin veya fotoğrafları buraya sürükleyin.', photoLimits: 'JPG, PNG veya WebP · en fazla 10 MB · en çok 10 fotoğraf', cover: 'Kapak fotoğrafı', makeCover: 'Kapak yap', remove: 'Kaldır',
    review: ['Temel bilgiler', 'Konum', 'Olanaklar', 'Fotoğraflar', 'Çalışma saatleri'], edit: 'Düzenle', nextDay: ' (ertesi gün)', draft: 'Taslak · oyuncular göremez', published: 'Yayında · oyuncular görebilir', pending: 'İnceleme bekliyor', suspended: 'Askıya alındı',
    draftNote: 'Bu saha özel taslak olarak kalır. Oyuncular henüz göremez.', liveNote: 'Kaydedince değişiklikler oyuncuların gördüğü yayındaki sahaya yansır.',
    saved: 'Değişiklikler kaydedildi.', invalid: 'Vurgulanan alanları kontrol edip tekrar deneyin.', error: 'Değişiklikler kaydedilemedi. Bilgileriniz burada; yeniden deneyin.',
    locationInvalid: '−90 ile 90 arasında enlem ve −180 ile 180 arasında boylam girin.', cityRequired: 'Bir şehir seçin.', nameRequired: 'Saha adını girin.', priceRequired: 'Saatlik fiyatı girin.', addressRequired: 'Sokak adresini girin.',
    addressPreview: 'Adres ve seçilen konum', noFacilities: 'Henüz olanak seçilmedi.', noPhotos: 'Henüz fotoğraf eklenmedi.', noHours: 'Çalışma saati ayarlanmadı.', selected: (count: number) => `${count} olanak seçildi · seçmek veya kaldırmak için karta dokunun`, photoSuccess: 'Fotoğraflar eklendi. İlk fotoğraf kapak oldu.', uploadError: 'Bir fotoğraf yüklenemedi. Dosyayı kontrol edip yeniden deneyin.',
    currency: (market: string) => market === 'TR' ? 'TRY' : 'IQD', status: (status: string) => status === 'published' ? 'Yayında · oyuncular görebilir' : status === 'pending_review' ? 'İnceleme bekliyor' : status === 'suspended' ? 'Askıya alındı' : status === 'archived' ? 'Arşivlendi' : 'Taslak · oyuncular göremez',
  },
  ar: {
    addHeading: 'لنضف ملعبك.', editHeading: 'يبدأ الملعب الأفضل من هنا.', addIntro: 'بعض التفاصيل الواضحة تساعد اللاعبين في العثور على الملعب المناسب.', editIntro: 'حدّث ما تغيّر، ثم راجع المعلومات واحفظها.',
    steps: ['الأساسيات', 'الموقع', 'المرافق', 'الصور', 'الساعات', 'المراجعة'],
    stepTitles: ['أخبرنا عن ملعبك', 'حدد مدخل الملعب', 'اجعل المباراة أكثر راحة', 'اعرض الملعب للاعبين', 'حدد أوقات الحجز', 'هل كل شيء جاهز؟'],
    stepHints: ['بعض التفاصيل الأساسية لبدء الإعلان.', 'انقر على الخريطة لوضع الدبوس أو اسحبه إلى المدخل.', 'اختر كل ما يتوفر في هذا الملعب.', 'تساعد الصور الواضحة اللاعبين في اختيار الملعب.', 'حدد ساعات العمل المعتادة لكل يوم.', 'راجع تفاصيل الملعب قبل الحفظ.'],
    continue: 'متابعة', back: 'رجوع', saveLater: 'حفظ لوقت لاحق', save: 'حفظ التغييرات', saving: 'جارٍ الحفظ…',
    mapTitle: 'حدد مدخل الملعب', mapHint: 'انقر على الخريطة لوضع الدبوس أو اسحبه إلى المدخل.', noLocation: 'لم يتم تحديد موقع بعد.', coordinates: (lat: number, lng: number) => `${lat.toFixed(6)}، ${lng.toFixed(6)}`,
    manual: 'تعديل الإحداثيات يدويًا', copySunday: 'نسخ الأحد إلى جميع الأيام', overnight: 'يعني وقت الإغلاق الأسبق أن الملعب يغلق في اليوم التالي.',
    dropTitle: 'أضف صورًا لملعبك', dropHint: 'اختر الصور من جهازك أو اسحبها إلى هنا.', photoLimits: 'JPG أو PNG أو WebP · حتى 10 ميغابايت للصورة · 10 صور كحد أقصى', cover: 'صورة الغلاف', makeCover: 'اجعلها الغلاف', remove: 'إزالة',
    review: ['الأساسيات', 'الموقع', 'المرافق', 'الصور', 'ساعات العمل'], edit: 'تعديل', nextDay: ' (اليوم التالي)', draft: 'مسودة · لا تظهر للاعبين', published: 'منشور · ظاهر للاعبين', pending: 'بانتظار المراجعة', suspended: 'موقوف',
    draftNote: 'سيبقى هذا الملعب مسودة خاصة ولن يظهر للاعبين بعد.', liveNote: 'ستظهر التغييرات للاعبين بعد حفظ الملعب المنشور.',
    saved: 'تم حفظ التغييرات.', invalid: 'تحقق من الحقول المحددة وحاول مجددًا.', error: 'تعذر حفظ التغييرات. بقيت بياناتك هنا؛ حاول مجددًا.',
    locationInvalid: 'أدخل خط عرض بين ‎−90 و90 وخط طول بين ‎−180 و180.', cityRequired: 'اختر مدينة.', nameRequired: 'أدخل اسم الملعب.', priceRequired: 'أدخل السعر للساعة.', addressRequired: 'أدخل عنوان الشارع.',
    addressPreview: 'العنوان والموقع المحدد', noFacilities: 'لم يتم اختيار مرافق بعد.', noPhotos: 'لم تتم إضافة صور بعد.', noHours: 'لم يتم تحديد ساعات العمل بعد.', selected: (count: number) => `تم اختيار ${count} من المرافق · انقر على البطاقة للإضافة أو الإزالة`, photoSuccess: 'تمت إضافة الصور. الصورة الأولى هي الغلاف.', uploadError: 'تعذر رفع إحدى الصور. تحقق من الملف وحاول مجددًا.',
    currency: (market: string) => market === 'TR' ? 'TRY' : 'IQD', status: (status: string) => status === 'published' ? 'منشور · ظاهر للاعبين' : status === 'pending_review' ? 'بانتظار المراجعة' : status === 'suspended' ? 'موقوف' : status === 'archived' ? 'مؤرشف' : 'مسودة · لا تظهر للاعبين',
  },
} as const;

function toPoint(latitude: string, longitude: string): Point | null {
  if (!latitude.trim() || !longitude.trim()) return null;
  const lat = Number(latitude);
  const lng = Number(longitude);
  return Number.isFinite(lat) && Number.isFinite(lng) && lat >= -90 && lat <= 90 && lng >= -180 && lng <= 180
    ? { lat, lng }
    : null;
}

function MapPicker({
  locale,
  market,
  point,
  onPick,
  text,
}: {
  locale: Locale;
  market: string;
  point: Point | null;
  onPick: (point: Point) => void;
  text: (typeof copy)[Locale];
}) {
  const host = useRef<HTMLDivElement>(null);
  const markerRef = useRef<import('maplibre-gl').Marker | null>(null);
  const mapRef = useRef<import('maplibre-gl').Map | null>(null);
  const placePointRef = useRef<(point: Point) => void>(() => {});
  const pointRef = useRef(point);
  const pickRef = useRef(onPick);
  const [state, setState] = useState<'loading' | 'ready' | 'error'>('loading');
  const [attempt, setAttempt] = useState(0);
  const marketRef = useRef(market);
  const localeRef = useRef(locale);
  useEffect(() => { pointRef.current = point; }, [point]);
  useEffect(() => { pickRef.current = onPick; }, [onPick]);
  useEffect(() => { marketRef.current = market; }, [market]);
  useEffect(() => { localeRef.current = locale; }, [locale]);

  useEffect(() => {
    let cancelled = false;
    let maplibreApi: typeof import('maplibre-gl') | undefined;
    let map: import('maplibre-gl').Map | undefined;
    let marker: import('maplibre-gl').Marker | undefined;
    let loaded = false;
    const timer = window.setTimeout(() => { if (!loaded && !cancelled) setState('error'); }, 15000);
    const report = (location: { lng: number; lat: number }) => pickRef.current({ lat: location.lat, lng: location.lng });
    const putMarker = (location: { lng: number; lat: number }) => {
      if (!map || !maplibreApi) return;
      if (!marker) {
        const pin = document.createElement('button');
        pin.type = 'button';
        pin.className = 'admin-venue-map-pin';
        pin.setAttribute('aria-label', localeRef.current === 'ar' ? 'دبوس موقع الملعب' : localeRef.current === 'tr' ? 'Saha konum pini' : 'Field location pin');
        marker = new maplibreApi.Marker({ element: pin, draggable: true, anchor: 'bottom' }).setLngLat(location).addTo(map);
        const element = marker.getElement();
        element.setAttribute('role', 'button');
        element.tabIndex = 0;
        element.addEventListener('keydown', (event) => {
          if (!['ArrowUp', 'ArrowDown', 'ArrowLeft', 'ArrowRight'].includes(event.key)) return;
          event.preventDefault();
          const current = marker?.getLngLat();
          if (!current || !marker) return;
          const delta = event.shiftKey ? 0.001 : 0.0001;
          const next = {
            lng: current.lng + (event.key === 'ArrowRight' ? delta : event.key === 'ArrowLeft' ? -delta : 0),
            lat: current.lat + (event.key === 'ArrowUp' ? delta : event.key === 'ArrowDown' ? -delta : 0),
          };
          marker.setLngLat(next);
          report(next);
        });
        marker.on('dragend', () => { if (marker) report(marker.getLngLat()); });
        markerRef.current = marker;
      }
      marker.setLngLat(location);
    };
    placePointRef.current = (next) => putMarker({ lng: next.lng, lat: next.lat });

    void import('maplibre-gl').then((maplibre) => {
      if (cancelled || !host.current) return;
      maplibreApi = maplibre;
      maplibre.setWorkerUrl(new URL('maplibre-gl/dist/maplibre-gl-worker.mjs', import.meta.url).toString());
      const current = pointRef.current;
      const center: [number, number] = current
        ? [current.lng, current.lat]
        : marketRef.current === 'TR' ? [32.8597, 39.9334] : [44.3661, 33.3152];
      map = new maplibre.Map({
        container: host.current,
        style: 'https://tiles.openfreemap.org/styles/liberty',
        center,
        zoom: current ? 14 : 10.5,
        attributionControl: { compact: true },
      });
      mapRef.current = map;
      map.addControl(new maplibre.NavigationControl({ showCompass: false }), 'top-right');
      if (current) putMarker({ lng: current.lng, lat: current.lat });
      map.on('click', (event) => putMarker(event.lngLat));
      map.once('load', () => { loaded = true; window.clearTimeout(timer); if (!cancelled) setState('ready'); });
      map.on('error', () => { if (!loaded && !cancelled) setState('error'); });
    }).catch(() => { if (!cancelled) setState('error'); });
    return () => {
      cancelled = true;
      window.clearTimeout(timer);
      map?.remove();
      mapRef.current = null;
      markerRef.current = null;
      placePointRef.current = () => {};
    };
  }, [attempt]);

  useEffect(() => {
    if (point) {
      placePointRef.current(point);
      mapRef.current?.easeTo({ center: [point.lng, point.lat], duration: 350 });
      return;
    }
    const center: [number, number] = market === 'TR' ? [32.8597, 39.9334] : [44.3661, 33.3152];
    mapRef.current?.easeTo({ center, zoom: 10.5, duration: 350 });
  }, [market, point]);
  return (
    <div className="admin-venue-mapbox">
      <div ref={host} className="admin-venue-map" role="application" aria-label={text.locationHint} tabIndex={0} />
      {state === 'loading' && <span className="admin-venue-map-status" role="status">{text.mapLoading}</span>}
      {state === 'error' && <div className="admin-venue-map-error" role="alert"><span>{text.mapError}</span><button type="button" onClick={() => { setState('loading'); setAttempt((value) => value + 1); }}>{text.mapRetry}</button></div>}
    </div>
  );
}

function defaultHours(initial: HoursDay[] = []): HoursDay[] {
  const byWeekday = new Map(initial.map((day) => [day.weekday, day]));
  return Array.from({ length: 7 }, (_, weekday) => {
    const item = byWeekday.get(weekday);
    return {
      weekday,
      is_closed: item?.is_closed ?? true,
      is_24_hours: item?.is_24_hours ?? false,
      opens_at: item?.opens_at?.slice(0, 5) ?? '09:00',
      closes_at: item?.closes_at?.slice(0, 5) ?? '17:00',
    };
  });
}

export default function AdminVenueEditor({
  locale,
  mode,
  action,
  markets = [],
  cities = [],
  venue,
  publicationStatus,
}: {
  locale: Locale;
  mode: 'create' | 'edit';
  action: VenueAction;
  markets?: MarketOption[];
  cities?: CityOption[];
  publicationStatus?: string;
  venue?: {
    id: string;
    marketId: string;
    cityId: string;
    name: string;
    area: string;
    address: string;
    latitude: number | null;
    longitude: number | null;
    description: string;
    phone: string;
    hourlyPriceMinor: number;
    facilities: string[];
    hours: HoursDay[];
    photos: PhotoOption[];
  };
}) {
  const t = copy[locale];
  const s = studio[locale];
  const router = useRouter();
  const [actionState, formAction, pending] = useActionState(action, { result: null } as VenueActionState);
  const [step, setStep] = useState(0);
  const [maxStep, setMaxStep] = useState(mode === 'edit' ? 5 : 0);
  const [market, setMarket] = useState(venue?.marketId ?? '');
  const [city, setCity] = useState(venue?.cityId ?? '');
  const [fieldName, setFieldName] = useState(venue?.name ?? '');
  const [description, setDescription] = useState(venue?.description ?? '');
  const [phone, setPhone] = useState(venue?.phone ?? '');
  const [hourlyPrice, setHourlyPrice] = useState(venue ? String(venue.marketId === 'TR' ? (venue.hourlyPriceMinor / 100).toFixed(2) : venue.hourlyPriceMinor) : '');
  const [area, setArea] = useState(venue?.area ?? '');
  const [address, setAddress] = useState(venue?.address ?? '');
  const [facilitySelection, setFacilitySelection] = useState(() => new Set(venue?.facilities ?? []));
  const [latitude, setLatitude] = useState(venue?.latitude?.toString() ?? '');
  const [longitude, setLongitude] = useState(venue?.longitude?.toString() ?? '');
  const [hours, setHours] = useState(() => defaultHours(venue?.hours));
  const [photos, setPhotos] = useState(() => venue?.photos ?? []);
  const [uploadedPhotoPaths, setUploadedPhotoPaths] = useState<string[]>([]);
  const [uploading, setUploading] = useState(false);
  const [uploadError, setUploadError] = useState(false);
  const [dragging, setDragging] = useState(false);
  const [dirty, setDirty] = useState(false);
  const [validationError, setValidationError] = useState('');
  const formRef = useRef<HTMLFormElement>(null);
  const fileInput = useRef<HTMLInputElement>(null);
  const dirtyRef = useRef(false);
  const markDirty = () => { dirtyRef.current = true; setDirty(true); };
  const point = useMemo(() => toPoint(latitude, longitude), [latitude, longitude]);
  const filteredCities = cities.filter((item) => item.marketId === market);
  const selectedCount = facilitySelection.size;
  const currency = market === 'TR' || venue?.marketId === 'TR' ? 'TRY' : 'IQD';
  const previewName = fieldName || (locale === 'ar' ? 'اسم الملعب' : locale === 'tr' ? 'Saha adı' : 'Field name');
  const previewArea = area;
  const previewDescription = description;
  const previewPrice = hourlyPrice;
  const previewPriceFormatted = previewPrice && Number.isFinite(Number(previewPrice)) ? new Intl.NumberFormat(locale, { maximumFractionDigits: currency === 'TRY' ? 2 : 0 }).format(Number(previewPrice)) : previewPrice;
  const previewCity = cities.find((item) => item.id === (city || venue?.cityId))?.name ?? '';
  const facilityLabels = venueFacilityGroups.reduce<string[]>((labels, group) => {
    group.facilities.forEach((item) => { if (facilitySelection.has(item.key)) labels.push(item.label[locale]); });
    return labels;
  }, []);
  const status = publicationStatus ?? 'draft';
  const statusLabel = s.status(status);

  useEffect(() => {
    if (actionState.result !== 'saved' || !actionState.venueId) return;
    dirtyRef.current = false;
    if (mode === 'create') router.replace(`/${locale}/admin/venues/${actionState.venueId}?created=1`);
  }, [actionState, locale, mode, router]);

  useEffect(() => {
    if (!dirty) return;
    const warn = (event: BeforeUnloadEvent) => { if (!dirtyRef.current) return; event.preventDefault(); event.returnValue = ''; };
    const confirmNavigation = (event: MouseEvent) => {
      const target = event.target;
      if (!(target instanceof Element)) return;
      const link = target.closest('a[href]');
      if (dirtyRef.current && link && !window.confirm(locale === 'ar' ? 'هل تريد المغادرة دون حفظ التغييرات؟' : locale === 'tr' ? 'Kaydetmeden ayrılmak istiyor musunuz?' : 'Leave without saving your changes?')) {
        event.preventDefault();
        event.stopPropagation();
      }
    };
    window.addEventListener('beforeunload', warn);
    document.addEventListener('click', confirmNavigation, true);
    return () => {
      window.removeEventListener('beforeunload', warn);
      document.removeEventListener('click', confirmNavigation, true);
    };
  }, [dirty, locale]);

  const choosePhotoFiles = async (selection: FileList | File[] | null) => {
    if (!selection) return;
    setUploadError(false);
    setUploading(true);
    markDirty();
    const supabase = createSupabaseBrowserClient();
    const { data: { user } } = await supabase.auth.getUser();
    if (!user) { setUploadError(true); setUploading(false); return; }
    const remaining = Math.max(0, 10 - photos.length);
    for (const file of Array.from(selection).slice(0, remaining)) {
      const extension = file.type === 'image/jpeg' ? 'jpg' : file.type === 'image/png' ? 'png' : file.type === 'image/webp' ? 'webp' : null;
      const signature = new Uint8Array(await file.slice(0, 12).arrayBuffer());
      const validSignature = file.type === 'image/jpeg'
        ? signature[0] === 0xff && signature[1] === 0xd8 && signature[2] === 0xff
        : file.type === 'image/png'
          ? signature.slice(0, 8).join(',') === '137,80,78,71,13,10,26,10'
          : file.type === 'image/webp'
            ? String.fromCharCode(...signature.slice(0, 4)) === 'RIFF' && String.fromCharCode(...signature.slice(8, 12)) === 'WEBP'
            : false;
      if (!extension || !validSignature || file.size < 12 || file.size > 10 * 1024 * 1024) { setUploadError(true); continue; }
      const path = `${user.id}/admin-draft/${crypto.randomUUID()}.${extension}`;
      const { error } = await supabase.storage.from('venue-onboarding').upload(path, file, { contentType: file.type, cacheControl: '3600', upsert: false });
      if (error) { setUploadError(true); continue; }
      const { data: signed } = await supabase.storage.from('venue-onboarding').createSignedUrl(path, 900);
      setPhotos((current) => [...current, { path, url: signed?.signedUrl ?? null, label: file.name }]);
      setUploadedPhotoPaths((current) => [...current, path]);
    }
    if (fileInput.current) fileInput.current.value = '';
    setUploading(false);
  };
  const toggleFacility = (key: string) => {
    markDirty();
    setFacilitySelection((current) => {
      const next = new Set(current);
      if (next.has(key)) next.delete(key); else next.add(key);
      return next;
    });
  };
  const updateHours = (weekday: number, patch: Partial<HoursDay>) => {
    markDirty();
    setHours((current) => current.map((day) => day.weekday === weekday ? { ...day, ...patch } : day));
  };
  const setPoint = (next: Point) => {
    setLatitude(next.lat.toFixed(6));
    setLongitude(next.lng.toFixed(6));
  };
  const removePhoto = (index: number) => {
    markDirty();
    setPhotos((current) => current.filter((_, itemIndex) => itemIndex !== index));
  };

  const validateStep = (currentStep: number) => {
    setValidationError('');
    const form = formRef.current;
    if (!form) return false;
    const invalid = (name: string) => {
      const element = form.elements.namedItem(name);
      if (element instanceof HTMLInputElement || element instanceof HTMLTextAreaElement || element instanceof HTMLSelectElement) {
        if (!element.checkValidity()) { element.reportValidity(); return true; }
      }
      return false;
    };
    if (currentStep === 0) {
      if (invalid('name')) return false;
      if (invalid('hourlyPrice')) return false;
      const phone = form.elements.namedItem('phone');
      if (phone instanceof HTMLInputElement) {
        phone.setCustomValidity(phone.value.trim() && phone.value.trim().length < 5 ? (locale === 'ar' ? 'أدخل رقم هاتف صحيحًا أو اترك الحقل فارغًا.' : locale === 'tr' ? 'Geçerli bir telefon numarası girin veya alanı boş bırakın.' : 'Enter a valid phone number or leave this field empty.') : '');
        if (!phone.checkValidity()) { phone.reportValidity(); return false; }
      }
    }
    if (currentStep === 1) {
      if (mode === 'create' && (!market || !city)) {
        setValidationError(!market ? t.chooseMarket : s.cityRequired);
        (form.querySelector(`[name="${!market ? 'market' : 'city'}"]`) as HTMLElement | null)?.focus();
        return false;
      }
      if (invalid('address')) return false;
      const hasAnyCoordinate = Boolean(latitude.trim() || longitude.trim());
      if (hasAnyCoordinate && !point) {
        setValidationError(s.locationInvalid);
        (form.elements.namedItem(latitude.trim() ? 'latitude' : 'longitude') as HTMLInputElement | null)?.focus();
        return false;
      }
    }
    if (currentStep === 4) {
      const openDay = hours.find((day) => !day.is_closed && !day.is_24_hours && day.opens_at === day.closes_at);
      if (openDay) {
        setValidationError(locale === 'ar' ? 'يجب أن يختلف وقت الفتح عن وقت الإغلاق. استخدم خيار 24 ساعة لليوم الكامل.' : locale === 'tr' ? 'Açılış ve kapanış saatleri farklı olmalı. Tam gün için 24 saat seçeneğini kullanın.' : 'Opening and closing times must differ. Choose 24 hours for an all-day schedule.');
        (form.elements.namedItem(`opens_${openDay.weekday}`) as HTMLInputElement | null)?.focus();
        return false;
      }
    }
    return true;
  };

  const goToStep = (next: number) => {
    if (next > step && !validateStep(step)) return;
    setValidationError('');
    setStep(next);
    setMaxStep((current) => Math.max(current, next));
    window.scrollTo({ top: 0, behavior: window.matchMedia('(prefers-reduced-motion: reduce)').matches ? 'instant' : 'smooth' });
  };

  const reviewHours = hours.map((day) => {
    const value = day.is_closed ? t.closed : day.is_24_hours ? t.allDay : `${day.opens_at} – ${day.closes_at}${day.closes_at < day.opens_at ? s.nextDay : ''}`;
    return <li key={day.weekday}><strong>{days[locale][day.weekday]}:</strong> {value}</li>;
  });

  return (
    <form
      ref={formRef}
      className="admin-venue-editor admin-venue-studio"
      action={formAction}
      noValidate
      onInput={() => { markDirty(); setValidationError(''); }}
      onChange={() => { markDirty(); setValidationError(''); }}
      onSubmit={(event) => {
        if (uploading || pending) { event.preventDefault(); return; }
        for (let current = 0; current <= 4; current += 1) {
          if (!validateStep(current)) {
            event.preventDefault();
            setStep(current);
            return;
          }
        }
        markDirty();
      }}
    >
      <input type="hidden" name="locale" value={locale} />
      {(mode === 'edit' || actionState.venueId) && <input type="hidden" name="venueId" value={mode === 'edit' ? venue?.id ?? '' : actionState.venueId ?? ''} />}
      {uploadedPhotoPaths.map((path) => <input key={path} type="hidden" name="uploadedPhotoPath" value={path} />)}
      <header className="admin-venue-studio-heading">
        <p className="eyebrow">SAHA · ADMIN</p>
        <h1>{mode === 'create' ? s.addHeading : s.editHeading}</h1>
        <p>{mode === 'create' ? s.addIntro : s.editIntro}</p>
      </header>

      <nav className="admin-venue-studio-steps" aria-label={locale === 'ar' ? 'خطوات تحرير الملعب' : locale === 'tr' ? 'Saha düzenleme adımları' : 'Field editing steps'}>
        {s.steps.map((label, index) => {
          const complete = index < step;
          const allowed = mode === 'edit' || index <= maxStep;
          return <button key={label} type="button" className={`${index === step ? 'is-active' : ''}${complete ? ' is-complete' : ''}`} aria-current={index === step ? 'step' : undefined} disabled={!allowed} onClick={() => goToStep(index)}>
            <span>{complete ? '✓' : `0${index + 1}`}</span>{label}
          </button>;
        })}
      </nav>

      <div className="admin-venue-studio-layout">
        <div className="admin-venue-studio-main">
          <section className="admin-venue-panel admin-venue-studio-panel" hidden={step !== 0} aria-labelledby="venue-basics-heading">
            <header className="admin-venue-panel-heading"><div><span className="admin-venue-step">01</span><div><h2 id="venue-basics-heading">{s.stepTitles[0]}</h2><p>{s.stepHints[0]}</p></div></div></header>
            <div className="admin-venue-fields">
              <label className="is-wide"><span>{t.fieldName}</span><input name="name" minLength={2} maxLength={160} required value={fieldName} onChange={(event) => setFieldName(event.target.value)} autoComplete="off" /></label>
              <label className="is-wide"><span>{t.description} <small>{locale === 'ar' ? 'اختياري' : locale === 'tr' ? 'İsteğe bağlı' : 'Optional'}</small></span><textarea name="description" rows={4} maxLength={4000} value={description} onChange={(event) => setDescription(event.target.value)} /></label>
              <p className="admin-venue-inline-hint is-wide">{locale === 'ar' ? 'تكفي جملة أو جملتان.' : locale === 'tr' ? 'Bir veya iki cümle yeterlidir.' : 'A sentence or two is plenty.'} · {description.length}/4000</p>
              <label><span>{t.contact}</span><input name="phone" type="tel" maxLength={32} autoComplete="tel" value={phone} onChange={(event) => setPhone(event.target.value)} /></label>
              <label><span>{t.hourlyPrice} · {currency}</span><input name="hourlyPrice" type="number" min={currency === 'TRY' ? '0.01' : '1'} step={currency === 'TRY' ? '0.01' : '1'} inputMode="decimal" required value={hourlyPrice} onChange={(event) => setHourlyPrice(event.target.value)} /></label>
              <p className="admin-venue-inline-hint is-wide">{t.currencyHint(market || venue?.marketId || 'IQ')}</p>
              <p className="admin-venue-studio-note is-wide"><span aria-hidden="true">ⓘ</span>{locale === 'ar' ? 'كل إعلان لملعب واحد قابل للحجز. أضف كل ملعب على حدة.' : locale === 'tr' ? 'Her ilan tek bir rezerve edilebilir futbol sahası içindir. Her sahayı ayrı ekleyin.' : 'One listing is for one bookable football field. Add each field separately.'}</p>
            </div>
          </section>

          <section className="admin-venue-panel admin-venue-studio-panel" hidden={step !== 1} aria-labelledby="venue-location-heading">
            <header className="admin-venue-panel-heading"><div><span className="admin-venue-step">02</span><div><h2 id="venue-location-heading">{s.stepTitles[1]}</h2><p>{s.stepHints[1]}</p></div></div></header>
            <div className="admin-venue-fields admin-venue-location-fields">
              {mode === 'create' ? <>
                <label><span>{t.market}</span><select name="market" required value={market} onChange={(event) => { setMarket(event.target.value); setCity(''); }}><option value="">{t.chooseMarket}</option>{markets.map((item) => <option key={item.id} value={item.id}>{item.id === 'IQ' ? t.iraq : t.turkey}</option>)}</select></label>
                <label><span>{t.city}</span><select name="city" required value={city} onChange={(event) => setCity(event.target.value)}><option value="">{t.chooseCity}</option>{filteredCities.map((item) => <option key={item.id} value={item.id}>{item.name}</option>)}</select></label>
              </> : <>
                <input type="hidden" name="market" value={venue?.marketId ?? ''} />
                <label><span>{t.market}</span><input value={venue?.marketId === 'IQ' ? t.iraq : t.turkey} readOnly /></label>
                <label><span>{t.city}</span><input value={cities.find((item) => item.id === venue?.cityId)?.name ?? ''} readOnly /></label>
              </>}
              <label><span>{t.area}</span><input name="area" maxLength={160} value={area} onChange={(event) => setArea(event.target.value)} /></label>
              <label className="is-wide"><span>{t.address}</span><textarea name="address" rows={2} minLength={3} maxLength={500} required value={address} onChange={(event) => setAddress(event.target.value)} /></label>
            </div>
            <div className="admin-venue-map-heading"><h3>{s.mapTitle}</h3><p>{s.mapHint}</p></div>
            {step === 1 && <MapPicker locale={locale} market={market || venue?.marketId || 'IQ'} point={point} onPick={(next) => { markDirty(); setPoint(next); }} text={t} />}
            {point ? <p className="admin-venue-coordinates-readout" role="status">{s.coordinates(point.lat, point.lng)}</p> : <p className="admin-venue-coordinates-readout">{s.noLocation}</p>}
            <details className="admin-venue-manual-coordinates">
              <summary>{s.manual}</summary>
              <div className="admin-venue-fields admin-venue-coordinate-fields">
                <label><span>{t.latitude}</span><input name="latitude" type="text" inputMode="decimal" autoComplete="off" dir="ltr" value={latitude} onChange={(event) => { markDirty(); setLatitude(event.target.value); }} placeholder="33.315200" /></label>
                <label><span>{t.longitude}</span><input name="longitude" type="text" inputMode="decimal" autoComplete="off" dir="ltr" value={longitude} onChange={(event) => { markDirty(); setLongitude(event.target.value); }} placeholder="44.366100" /></label>
              </div>
            </details>
            {validationError && step === 1 && <p className="admin-venue-feedback is-error" role="alert">{validationError}</p>}
            <p className="admin-venue-studio-note"><span aria-hidden="true">ⓘ</span>{locale === 'ar' ? 'اختر مدخل اللاعبين، خصوصًا إذا كان للمكان أكثر من بوابة.' : locale === 'tr' ? 'Özellikle birden fazla kapı varsa oyuncu girişini işaretleyin.' : 'Use the players’ entrance, especially if the venue has more than one gate.'}</p>
          </section>

          <section className="admin-venue-panel admin-venue-studio-panel" hidden={step !== 2} aria-labelledby="venue-facilities-heading">
            <header className="admin-venue-panel-heading"><div><span className="admin-venue-step">03</span><div><h2 id="venue-facilities-heading">{s.stepTitles[2]}</h2><p>{s.stepHints[2]}</p></div></div></header>
            <p className="admin-venue-studio-selected" role="status">✓ &nbsp;{s.selected(selectedCount)}</p>
            <div className="admin-venue-facility-groups">
              {venueFacilityGroups.map((group) => <fieldset className="admin-venue-facility-group" key={group.id}>
                <legend>{group.label[locale]}</legend>
                <div className="admin-venue-facility-grid">
                  {group.facilities.map((facility) => <label className={facilitySelection.has(facility.key) ? 'is-selected' : ''} key={facility.key}>
                    <input type="checkbox" name="facilities" value={facility.key} checked={facilitySelection.has(facility.key)} onChange={() => toggleFacility(facility.key)} />
                    <span className="admin-venue-checkmark" aria-hidden="true">✓</span><span>{facility.label[locale]}</span>
                  </label>)}
                </div>
              </fieldset>)}
            </div>
          </section>

          <section className="admin-venue-panel admin-venue-studio-panel" hidden={step !== 3} aria-labelledby="venue-photos-heading">
            <header className="admin-venue-panel-heading"><div><span className="admin-venue-step">04</span><div><h2 id="venue-photos-heading">{s.stepTitles[3]}</h2><p>{s.stepHints[3]}</p></div></div><span className="admin-venue-selected-count">{photos.length} / 10</span></header>
            <div className={`admin-venue-photo-drop${dragging ? ' is-dragging' : ''}${uploading ? ' is-uploading' : ''}`} onDragOver={(event) => { event.preventDefault(); setDragging(true); }} onDragLeave={(event) => { if (!event.currentTarget.contains(event.relatedTarget as Node | null)) setDragging(false); }} onDrop={(event) => { event.preventDefault(); setDragging(false); void choosePhotoFiles(event.dataTransfer.files); }}>
              <span className="admin-venue-photo-icon" aria-hidden="true">▧</span>
              <strong>{s.dropTitle}</strong><p>{s.dropHint}</p>
              <button className="primary-button" type="button" onClick={() => fileInput.current?.click()} disabled={uploading || photos.length >= 10}>{uploading ? t.uploadingPhotos : `＋  ${t.choosePhotos}`}</button>
              <small>{s.photoLimits}</small>
              <input ref={fileInput} className="admin-venue-file-input" type="file" accept="image/jpeg,image/png,image/webp" multiple disabled={uploading} onChange={(event) => void choosePhotoFiles(event.target.files)} />
            </div>
            {photos.length > 0 && <div className="admin-venue-studio-photo-grid">{photos.map((photo, index) => <article className="admin-venue-studio-photo" key={`${photo.url ?? photo.path}-${index}`}>
              {photo.url ? <Image unoptimized width={420} height={220} src={photo.url} alt={photo.label ?? `${t.photos} ${index + 1}`} /> : <span className="admin-venue-photo-private" aria-hidden="true">▧</span>}
              {photo.url && !photo.path && <input type="hidden" name="photoUrl" value={photo.url} />}
              {photo.path && <input type="hidden" name="photoPath" value={photo.path} />}
              {index === 0 ? <span className="admin-venue-cover-label">✓ {s.cover}</span> : <button type="button" className="admin-venue-make-cover" onClick={() => { markDirty(); setPhotos((current) => { const reordered = [...current]; const [cover] = reordered.splice(index, 1); reordered.unshift(cover); return reordered; }); }}>{s.makeCover}</button>}
              <button type="button" className="admin-venue-photo-remove" aria-label={`${s.remove}: ${photo.label ?? index + 1}`} onClick={() => removePhoto(index)}>×</button>
            </article>)}</div>}
            {photos.length === 0 && <p className="admin-venue-empty-photos">{s.noPhotos}</p>}
            {uploadError && <p className="admin-venue-feedback is-error" role="alert">{s.uploadError}</p>}
            <p className="admin-venue-studio-note"><span aria-hidden="true">ⓘ</span>{locale === 'ar' ? 'الصورة الأولى هي صورة الغلاف. الصور اختيارية للمسودة.' : locale === 'tr' ? 'İlk fotoğraf kapak olur. Taslak için fotoğraf zorunlu değildir.' : 'Your first photo is the cover. Photos are optional while your field is a draft.'}</p>
          </section>

          <section className="admin-venue-panel admin-venue-studio-panel" hidden={step !== 4} aria-labelledby="venue-hours-heading">
            <header className="admin-venue-panel-heading"><div><span className="admin-venue-step">05</span><div><h2 id="venue-hours-heading">{s.stepTitles[4]}</h2><p>{s.stepHints[4]}</p></div></div></header>
            <p className="admin-venue-hours-callout">◷ &nbsp;{s.overnight}</p>
            <div className="admin-venue-week-heading"><h3>{locale === 'ar' ? 'الجدول الأسبوعي' : locale === 'tr' ? 'Haftalık program' : 'Weekly schedule'}</h3><button type="button" className="secondary-button" onClick={() => { markDirty(); const sunday = hours[0]; setHours((current) => current.map((day) => ({ ...sunday, weekday: day.weekday }))); }}>{s.copySunday}</button></div>
            <div className="admin-venue-hours-list">
              {hours.map((day) => <div className="admin-venue-studio-hours-row" key={day.weekday}>
                <strong className="admin-venue-day">{days[locale][day.weekday]}</strong>
                <input type="hidden" name={`closed_${day.weekday}`} value={day.is_closed ? 'on' : ''} />
                <input type="hidden" name={`allDay_${day.weekday}`} value={day.is_24_hours ? 'on' : ''} />
                <select aria-label={`${days[locale][day.weekday]} status`} value={day.is_closed ? 'closed' : day.is_24_hours ? 'allDay' : 'open'} onChange={(event) => {
                  const value = event.target.value;
                  updateHours(day.weekday, { is_closed: value === 'closed', is_24_hours: value === 'allDay' });
                }}>
                  <option value="closed">{t.closed}</option><option value="open">{t.openDay}</option><option value="allDay">{t.allDay}</option>
                </select>
                <label className="admin-venue-time-control"><span>{t.opens}</span><input type="time" name={`opens_${day.weekday}`} value={day.opens_at} required={!day.is_closed && !day.is_24_hours} disabled={day.is_closed || day.is_24_hours} onChange={(event) => updateHours(day.weekday, { opens_at: event.target.value })} /></label>
                <span aria-hidden="true" className="admin-venue-hours-dash">–</span>
                <label className="admin-venue-time-control"><span>{t.closes}</span><input type="time" name={`closes_${day.weekday}`} value={day.closes_at} required={!day.is_closed && !day.is_24_hours} disabled={day.is_closed || day.is_24_hours} onChange={(event) => updateHours(day.weekday, { closes_at: event.target.value })} /></label>
              </div>)}
            </div>
            <p className="admin-venue-inline-hint">{locale === 'ar' ? 'يمكنك ترك الأيام مغلقة وإكمال الجدول لاحقًا.' : locale === 'tr' ? 'Günleri kapalı bırakıp programı daha sonra tamamlayabilirsiniz.' : 'You can leave days closed and finish the schedule later.'}</p>
            {validationError && step === 4 && <p className="admin-venue-feedback is-error" role="alert">{validationError}</p>}
          </section>

          <section className="admin-venue-panel admin-venue-studio-panel admin-venue-review-panel" hidden={step !== 5} aria-labelledby="venue-review-heading">
            <header className="admin-venue-panel-heading"><div><span className="admin-venue-step">✓</span><div><h2 id="venue-review-heading">{s.stepTitles[5]}</h2><p>{s.stepHints[5]}</p></div></div></header>
            <p className="admin-venue-review-status">♢ &nbsp;{mode === 'create' ? s.draftNote : status === 'published' ? s.liveNote : s.draftNote}</p>
            <section className="admin-venue-review-block"><h3>{s.review[0]} <button type="button" onClick={() => goToStep(0)}>{s.edit}</button></h3><p>{fieldName || '—'}</p><p>{previewPrice ? `${previewPriceFormatted} ${currency} / hour` : '—'}{phone ? ` · ${phone}` : ''}</p>{previewDescription && <p>{previewDescription}</p>}</section>
            <section className="admin-venue-review-block"><h3>{s.review[1]} <button type="button" onClick={() => goToStep(1)}>{s.edit}</button></h3><p>{[address, previewArea, previewCity, market].filter(Boolean).join(', ') || '—'}</p><p>{point ? `${locale === 'ar' ? 'الإحداثيات' : locale === 'tr' ? 'Koordinatlar' : 'Coordinates'}: ${s.coordinates(point.lat, point.lng)}` : s.noLocation}</p></section>
            <section className="admin-venue-review-block"><h3>{s.review[2]} <button type="button" onClick={() => goToStep(2)}>{s.edit}</button></h3><p>{facilityLabels.join(' · ') || s.noFacilities}</p></section>
            <section className="admin-venue-review-block"><h3>{s.review[3]} <button type="button" onClick={() => goToStep(3)}>{s.edit}</button></h3><p>{photos.length ? `${photos.length} · ${s.cover}: ${photos[0]?.label ?? '1'}` : s.noPhotos}</p>{photos[0]?.url && <Image unoptimized width={180} height={90} src={photos[0].url} alt={s.cover} />}</section>
            <section className="admin-venue-review-block"><h3>{s.review[4]} <button type="button" onClick={() => goToStep(4)}>{s.edit}</button></h3><ul>{reviewHours}</ul></section>
          </section>

          {(validationError || actionState.result === 'invalid' || actionState.result === 'save_error' || actionState.result === 'archived') && <p className="admin-venue-feedback is-error" role="alert">{validationError || (actionState.result === 'invalid' ? s.invalid : actionState.result === 'archived' ? (locale === 'ar' ? 'هذا الملعب مؤرشف ولا يمكن تعديله.' : locale === 'tr' ? 'Bu saha arşivlendi ve düzenlenemez.' : 'This field is archived and cannot be edited.') : s.error)}</p>}
          {actionState.result === 'saved' && mode === 'edit' && <p className="admin-venue-feedback is-success" role="status">{s.saved}</p>}
          {actionState.result === 'saved' && mode === 'create' && <p className="admin-venue-feedback is-success" role="status">{s.saved}</p>}
          {actionState.result === 'opening_hours_conflict' && <p className="admin-venue-feedback is-error" role="alert">{locale === 'ar' ? 'تعارضت ساعات العمل مع عملية حفظ أخرى. أعد المحاولة.' : locale === 'tr' ? 'Çalışma saatleri başka bir kayıtla çakıştı. Tekrar deneyin.' : 'The opening hours conflicted with another save. Please retry.'}</p>}

          <footer className="admin-venue-editor-footer admin-venue-studio-footer">
            <button className="secondary-button" type="button" disabled={step === 0} onClick={() => { setStep((current) => Math.max(0, current - 1)); setValidationError(''); }}>{s.back}</button>
            <div className="admin-venue-footer-actions">
              {mode === 'create' && <button className="admin-venue-save-later" type="submit" disabled={pending || uploading}>{pending ? s.saving : s.saveLater}</button>}
              {step < 5 ? <button className="primary-button" type="button" onClick={() => goToStep(step + 1)}>{s.continue} <span aria-hidden="true">→</span></button> : <button className="primary-button" type="submit" disabled={pending || uploading}>{pending ? s.saving : mode === 'create' ? t.create : s.save}</button>}
            </div>
          </footer>
        </div>

        <aside className="admin-venue-studio-aside" aria-label={locale === 'ar' ? 'معاينة الملعب' : locale === 'tr' ? 'Saha önizlemesi' : 'Field preview'}>
          <div className="admin-venue-preview-heading"><strong>{locale === 'ar' ? 'ملعبك باختصار' : locale === 'tr' ? 'SAHANIZ KISACA' : 'YOUR FIELD, AT A GLANCE'}</strong><span>{locale === 'ar' ? 'معاينة مباشرة' : locale === 'tr' ? 'Canlı önizleme' : 'Live preview'}</span></div>
          <article className="admin-venue-preview-card">
            {photos[0]?.url ? <Image unoptimized width={640} height={360} className="admin-venue-preview-cover" src={photos[0].url} alt="" /> : <div className="admin-venue-pitch" role="img" aria-label={locale === 'ar' ? 'رسم توضيحي لملعب كرة قدم' : locale === 'tr' ? 'Futbol sahası çizimi' : 'Football field illustration'}><svg viewBox="0 0 420 220" aria-hidden="true"><rect x="42" y="25" width="336" height="170" rx="5"/><line x1="210" y1="25" x2="210" y2="195"/><circle cx="210" cy="110" r="34"/><circle cx="210" cy="110" r="3"/><rect x="42" y="70" width="50" height="80"/><rect x="328" y="70" width="50" height="80"/><rect x="42" y="87" width="23" height="46"/><rect x="355" y="87" width="23" height="46"/></svg><span>{locale === 'ar' ? 'تبدأ مباراتك القادمة هنا' : locale === 'tr' ? 'SIRADAKİ MAÇINIZ BURADA BAŞLIYOR' : 'YOUR NEXT GREAT MATCH STARTS HERE'}</span></div>}
            <div className="admin-venue-preview-body"><span className={`admin-venue-preview-status is-${status}`}>● &nbsp;{statusLabel}</span><h2>{previewName}</h2><p className="admin-venue-preview-place">⌖ &nbsp;{[previewCity, previewArea].filter(Boolean).join(', ') || s.noLocation}</p>
              <div className="admin-venue-preview-chips">{facilityLabels.slice(0, 3).map((label) => <span key={label}>{label}</span>)}{facilityLabels.length > 3 && <span>+{facilityLabels.length - 3}</span>}</div>
              <div className="admin-venue-preview-price"><strong>{previewPriceFormatted || '—'}</strong> <span>{currency} / {locale === 'ar' ? 'ساعة' : locale === 'tr' ? 'saat' : 'hour'}</span></div>
            </div>
          </article>
          <div className="admin-venue-preview-help"><h3>{step === 0 ? (locale === 'ar' ? 'ابدأ بالمعلومات الأساسية' : locale === 'tr' ? 'Temel bilgilerle başlayın' : 'Start with the essentials') : step === 1 ? (locale === 'ar' ? 'ساعد اللاعبين على إيجاد المدخل' : locale === 'tr' ? 'Oyuncuların girişi bulmasına yardım edin' : 'Make the entrance easy to find') : step === 2 ? (locale === 'ar' ? 'اختر المتاح فقط' : locale === 'tr' ? 'Yalnızca mevcut olanları seçin' : 'Only select what’s available') : step === 3 ? (locale === 'ar' ? 'الصورة الجيدة تصنع فرقًا' : locale === 'tr' ? 'İyi fotoğraf fark yaratır' : 'A good photo makes a difference') : step === 4 ? (locale === 'ar' ? 'اجعل ساعات العمل واقعية' : locale === 'tr' ? 'Saatleri doğru belirleyin' : 'Keep your hours realistic') : (locale === 'ar' ? 'تحقق أخيرًا ثم احفظ' : locale === 'tr' ? 'Son kontrolü yapıp kaydedin' : 'A final check, then save')}</h3><p>{step === 0 ? (locale === 'ar' ? 'استخدم اسمًا يعرفه اللاعبون. يمكنك تعديل هذه التفاصيل لاحقًا.' : locale === 'tr' ? 'Oyuncuların tanıyacağı bir ad kullanın. Bu bilgileri sonra değiştirebilirsiniz.' : 'Use a name players will recognize. You can always change these details later.') : step === 4 ? s.overnight : step === 5 && status === 'published' ? s.liveNote : s.stepHints[step]}</p><ul><li>✓ &nbsp;{locale === 'ar' ? 'معلومات واضحة وأسئلة أقل' : locale === 'tr' ? 'Açık bilgiler, daha az soru' : 'Clear information, fewer questions'}</li><li>✓ &nbsp;{locale === 'ar' ? 'راجع كل شيء قبل الحفظ' : locale === 'tr' ? 'Kaydetmeden önce her şeyi inceleyin' : 'Review everything before saving'}</li><li>♧ &nbsp;{status === 'published' ? s.liveNote : locale === 'ar' ? 'لن يتم النشر تلقائيًا' : locale === 'tr' ? 'Otomatik olarak yayınlanmaz' : 'Nothing goes live automatically'}</li></ul></div>
        </aside>
      </div>
    </form>
  );
}
