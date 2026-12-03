export const locales = ['ar', 'tr', 'en'] as const;
export type Locale = (typeof locales)[number];

export function isLocale(value: string): value is Locale {
  return locales.some((locale) => locale === value);
}

export function localeDirection(locale: Locale): 'rtl' | 'ltr' {
  return locale === 'ar' ? 'rtl' : 'ltr';
}

export function preferredLocale(acceptLanguage: string | null): Locale {
  if (!acceptLanguage) return 'en';
  for (const preference of acceptLanguage.split(',')) {
    const base = preference.trim().split(';')[0].split('-')[0].toLowerCase();
    if (isLocale(base)) return base;
  }
  return 'en';
}

export const venueFacilityGroups = [
  {
    id: 'pitch',
    label: { en: 'Pitch', tr: 'Saha', ar: 'الملعب' },
    facilities: [
      { key: 'artificial_turf', label: { en: 'Artificial turf', tr: 'Sentetik çim', ar: 'عشب صناعي' } },
      { key: 'natural_grass', label: { en: 'Natural grass', tr: 'Doğal çim', ar: 'عشب طبيعي' } },
      { key: 'indoor_field', label: { en: 'Indoor field', tr: 'Kapalı saha', ar: 'ملعب داخلي' } },
      { key: 'outdoor_field', label: { en: 'Outdoor field', tr: 'Açık saha', ar: 'ملعب خارجي' } },
      { key: 'covered_roof', label: { en: 'Covered roof', tr: 'Kapalı çatı', ar: 'سقف مغطى' } },
      { key: 'floodlights', label: { en: 'Floodlights', tr: 'Projektör ışıkları', ar: 'كشافات' } },
    ],
  },
  {
    id: 'match',
    label: { en: 'Match setup', tr: 'Maç düzeni', ar: 'تجهيزات المباراة' },
    facilities: [
      { key: '5v5', label: { en: '5v5', tr: '5’e 5', ar: '5 ضد 5' } },
      { key: '6v6', label: { en: '6v6', tr: '6’ya 6', ar: '6 ضد 6' } },
      { key: '7v7', label: { en: '7v7', tr: '7’ye 7', ar: '7 ضد 7' } },
      { key: '11v11', label: { en: '11v11', tr: '11’e 11', ar: '11 ضد 11' } },
      { key: 'scoreboard', label: { en: 'Scoreboard', tr: 'Skor tabelası', ar: 'لوحة النتائج' } },
      { key: 'spectator_seating', label: { en: 'Spectator seating', tr: 'Seyirci tribünü', ar: 'مقاعد للمشاهدين' } },
    ],
  },
  {
    id: 'player',
    label: { en: 'Player amenities', tr: 'Oyuncu olanakları', ar: 'مرافق اللاعبين' },
    facilities: [
      { key: 'player_amenities', label: { en: 'Player amenities', tr: 'Oyuncu olanakları', ar: 'مرافق اللاعبين' } },
      { key: 'changing_rooms', label: { en: 'Changing rooms', tr: 'Soyunma odaları', ar: 'غرف تبديل الملابس' } },
      { key: 'showers', label: { en: 'Showers', tr: 'Duşlar', ar: 'دُشّ' } },
      { key: 'toilets', label: { en: 'Toilets', tr: 'Tuvaletler', ar: 'دورات مياه' } },
      { key: 'lockers', label: { en: 'Lockers', tr: 'Dolaplar', ar: 'خزائن' } },
      { key: 'first_aid_kit', label: { en: 'First-aid kit', tr: 'İlk yardım çantası', ar: 'حقيبة إسعافات أولية' } },
      { key: 'drinking_water', label: { en: 'Drinking water', tr: 'İçme suyu', ar: 'مياه للشرب' } },
      { key: 'football_provided', label: { en: 'Football provided', tr: 'Top sağlanır', ar: 'كرة قدم متوفرة' } },
      { key: 'training_bibs', label: { en: 'Training bibs', tr: 'Antrenman yelekleri', ar: 'صدريات تدريب' } },
      { key: 'equipment_rental', label: { en: 'Equipment rental', tr: 'Ekipman kiralama', ar: 'تأجير معدات' } },
    ],
  },
  {
    id: 'parking',
    label: { en: 'Parking & services', tr: 'Otopark ve hizmetler', ar: 'مواقف وخدمات' },
    facilities: [
      { key: 'free_parking', label: { en: 'Free parking', tr: 'Ücretsiz otopark', ar: 'موقف مجاني' } },
      { key: 'paid_parking', label: { en: 'Paid parking', tr: 'Ücretli otopark', ar: 'موقف مدفوع' } },
      { key: 'cafe', label: { en: 'Café', tr: 'Kafe', ar: 'مقهى' } },
      { key: 'snacks_drinks', label: { en: 'Snacks & drinks', tr: 'Atıştırmalık ve içecekler', ar: 'وجبات خفيفة ومشروبات' } },
      { key: 'wifi', label: { en: 'Wi-Fi', tr: 'Wi-Fi', ar: 'واي فاي' } },
      { key: 'air_conditioning', label: { en: 'Air conditioning', tr: 'Klima', ar: 'تكييف' } },
      { key: 'heating', label: { en: 'Heating', tr: 'Isıtma', ar: 'تدفئة' } },
      { key: 'prayer_room', label: { en: 'Prayer room', tr: 'Mescit', ar: 'مصلى' } },
      { key: 'security_cameras', label: { en: 'Security cameras', tr: 'Güvenlik kameraları', ar: 'كاميرات مراقبة' } },
      { key: 'wheelchair_access', label: { en: 'Wheelchair access', tr: 'Tekerlekli sandalye erişimi', ar: 'دخول للكراسي المتحركة' } },
    ],
  },
  {
    id: 'extra',
    label: { en: 'Extra services', tr: 'Ek hizmetler', ar: 'خدمات إضافية' },
    facilities: [
      { key: 'referee_available', label: { en: 'Referee available', tr: 'Hakem bulunur', ar: 'حكم متاح' } },
      { key: 'match_recording', label: { en: 'Match recording', tr: 'Maç kaydı', ar: 'تسجيل المباراة' } },
      { key: 'live_streaming', label: { en: 'Live streaming', tr: 'Canlı yayın', ar: 'بث مباشر' } },
      { key: 'photography', label: { en: 'Photography', tr: 'Fotoğraf çekimi', ar: 'تصوير فوتوغرافي' } },
      { key: 'coaching', label: { en: 'Coaching', tr: 'Antrenörlük', ar: 'تدريب' } },
      { key: 'equipment_shop', label: { en: 'Equipment shop', tr: 'Ekipman mağazası', ar: 'متجر معدات' } },
    ],
  },
] as const;

export const messages = {
  en: {
    ownerTitle: 'Field owner dashboard',
    adminTitle: 'Saha administration',
    foundation: 'Project foundation is ready.',
    noData:
      'Field data will appear after secure sign-in and onboarding are implemented.',
    language: 'Language',
    theme: 'Appearance',
    system: 'System',
    light: 'Light',
    dark: 'Dark',
  },
  ar: {
    ownerTitle: 'لوحة مالك الملعب',
    adminTitle: 'إدارة ساحة',
    foundation: 'أساس المشروع جاهز.',
    noData: 'ستظهر بيانات الملاعب بعد تنفيذ تسجيل الدخول الآمن وإضافة الملاعب.',
    language: 'اللغة',
    theme: 'المظهر',
    system: 'النظام',
    light: 'فاتح',
    dark: 'داكن',
  },
  tr: {
    ownerTitle: 'Saha sahibi paneli',
    adminTitle: 'Saha yönetimi',
    foundation: 'Proje temeli hazır.',
    noData:
      'Saha verileri güvenli giriş ve kayıt tamamlandıktan sonra görünecek.',
    language: 'Dil',
    theme: 'Görünüm',
    system: 'Sistem',
    light: 'Açık',
    dark: 'Koyu',
  },
} as const;
