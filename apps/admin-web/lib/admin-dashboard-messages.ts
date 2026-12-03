export type AdminDashboardLocale = 'en' | 'tr' | 'ar';
export type AdminNavKey = 'home' | 'applications' | 'fields' | 'bookings' | 'people' | 'money' | 'support' | 'reports' | 'settings';

type DashboardMessages = {
  workspace: string;
  mainNavigation: string;
  moreNavigation: string;
  chooseLanguage: string;
  appearance: string;
  systemTheme: string;
  lightTheme: string;
  darkTheme: string;
  notifications: string;
  more: string;
  close: string;
  signOut: string;
  goodMorning: string;
  goodAfternoon: string;
  goodEvening: string;
  waitingCount: (count: number) => string;
  nav: Record<AdminNavKey, string>;
  helper: Record<Exclude<AdminNavKey, 'home'>, string>;
};

export const adminDashboardMessages: Record<AdminDashboardLocale, DashboardMessages> = {
  en: {
    workspace: 'SAHA administration',
    mainNavigation: 'Main navigation',
    moreNavigation: 'More navigation',
    chooseLanguage: 'Choose language',
    appearance: 'Appearance',
    systemTheme: 'System appearance',
    lightTheme: 'Light appearance',
    darkTheme: 'Dark appearance',
    notifications: 'Notifications',
    more: 'More',
    close: 'Close',
    signOut: 'Sign out',
    goodMorning: 'Good morning',
    goodAfternoon: 'Good afternoon',
    goodEvening: 'Good evening',
    waitingCount: (count) => `${count} waiting`,
    nav: {
      home: 'Home',
      applications: 'Applications',
      fields: 'Fields',
      bookings: 'Bookings',
      people: 'People',
      money: 'Money',
      support: 'Support',
      reports: 'Reports',
      settings: 'Settings',
    },
    helper: {
      applications: 'People who want to list a field.',
      fields: 'Every football field on SAHA.',
      bookings: 'Every booking on SAHA. IQD and TRY are never added together.',
      people: 'Owners and customers.',
      money: 'Subscriptions and the payments owners send to SAHA.',
      support: 'Refund cases and reviews.',
      reports: 'How SAHA is doing, and what happened.',
      settings: 'Cities and safety.',
    },
  },
  tr: {
    workspace: 'SAHA yönetimi',
    mainNavigation: 'Ana gezinme',
    moreNavigation: 'Diğer sayfalar',
    chooseLanguage: 'Dil seçin',
    appearance: 'Görünüm',
    systemTheme: 'Sistem görünümü',
    lightTheme: 'Açık görünüm',
    darkTheme: 'Koyu görünüm',
    notifications: 'Bildirimler',
    more: 'Diğer',
    close: 'Kapat',
    signOut: 'Çıkış yap',
    goodMorning: 'Günaydın',
    goodAfternoon: 'İyi günler',
    goodEvening: 'İyi akşamlar',
    waitingCount: (count) => `${count} bekliyor`,
    nav: {
      home: 'Ana sayfa',
      applications: 'Başvurular',
      fields: 'Sahalar',
      bookings: 'Rezervasyonlar',
      people: 'Kişiler',
      money: 'Para',
      support: 'Destek',
      reports: 'Raporlar',
      settings: 'Ayarlar',
    },
    helper: {
      applications: 'Saha listelemek isteyenler.',
      fields: "SAHA'daki tüm futbol sahaları.",
      bookings: 'SAHA’daki tüm rezervasyonlar. IQD ve TRY hiçbir zaman toplanmaz.',
      people: 'Saha sahipleri ve müşteriler.',
      money: 'Abonelikler ve sahiplerin SAHA’ya gönderdiği ödemeler.',
      support: 'İade talepleri ve değerlendirmeler.',
      reports: 'SAHA’nın durumu ve gerçekleşenler.',
      settings: 'Şehirler ve güvenlik.',
    },
  },
  ar: {
    workspace: 'إدارة ساحة',
    mainNavigation: 'التنقل الرئيسي',
    moreNavigation: 'المزيد من الصفحات',
    chooseLanguage: 'اختيار اللغة',
    appearance: 'المظهر',
    systemTheme: 'مظهر النظام',
    lightTheme: 'المظهر الفاتح',
    darkTheme: 'المظهر الداكن',
    notifications: 'الإشعارات',
    more: 'المزيد',
    close: 'إغلاق',
    signOut: 'تسجيل الخروج',
    goodMorning: 'صباح الخير',
    goodAfternoon: 'مساء الخير',
    goodEvening: 'مساء الخير',
    waitingCount: (count) => `${count} قيد الانتظار`,
    nav: {
      home: 'الرئيسية',
      applications: 'الطلبات',
      fields: 'الملاعب',
      bookings: 'الحجوزات',
      people: 'الأشخاص',
      money: 'المالية',
      support: 'الدعم',
      reports: 'التقارير',
      settings: 'الإعدادات',
    },
    helper: {
      applications: 'أشخاص يريدون إدراج ملعب.',
      fields: 'كل ملاعب كرة القدم على ساحة.',
      bookings: 'كل حجوزات ساحة. لا نجمع IQD وTRY مطلقًا.',
      people: 'أصحاب الملاعب والعملاء.',
      money: 'الاشتراكات والمدفوعات التي يرسلها أصحاب الملاعب إلى ساحة.',
      support: 'طلبات الاسترداد والتقييمات.',
      reports: 'أداء ساحة وما حدث.',
      settings: 'المدن والسلامة.',
    },
  },
};
