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
