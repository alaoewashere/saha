'use client';
import * as Select from '@radix-ui/react-select';
import { useEffect, useState } from 'react';
import { Icon, Brand, SahaPlayerIcon, SahaWordmark } from './index';
import { uiCopy } from './copy';
import { PageHeader } from './dashboard';
type Option = { value: string; label: string; icon?: string; detail?: string };
export function CustomSelect({
  label,
  value,
  defaultValue,
  onValueChange,
  options,
  icon,
  name,
  required,
  dir = 'ltr',
  compact = false,
}: {
  label: string;
  value?: string;
  defaultValue?: string;
  onValueChange?: (value: string) => void;
  options: readonly Option[];
  icon?: string;
  name?: string;
  required?: boolean;
  dir?: 'rtl' | 'ltr';
  compact?: boolean;
}) {
  return (
    <Select.Root
      value={value}
      defaultValue={defaultValue}
      onValueChange={onValueChange}
      name={name}
      required={required}
      dir={dir}
    >
      <Select.Trigger
        aria-label={label}
        className={`select-trigger ${compact ? 'select-compact' : ''}`}
      >
        {icon && <Icon name={icon} />}
        <Select.Value placeholder={label} />
        <Select.Icon className="select-chevron">
          <Icon name="chevron" />
        </Select.Icon>
      </Select.Trigger>
      <Select.Portal>
        <Select.Content
          className="select-content"
          position="popper"
          sideOffset={8}
          align="end"
          collisionPadding={12}
          dir={dir}
        >
          <Select.Viewport className="select-viewport">
            {options.map((option) => (
              <Select.Item
                key={option.value}
                value={option.value}
                className="select-option"
              >
                {option.icon && <Icon name={option.icon} />}
                <span className="select-option-copy">
                  <Select.ItemText>{option.label}</Select.ItemText>
                  {option.detail && <small>{option.detail}</small>}
                </span>
                <Select.ItemIndicator className="select-check">
                  <Icon name="check" />
                </Select.ItemIndicator>
              </Select.Item>
            ))}
          </Select.Viewport>
        </Select.Content>
      </Select.Portal>
    </Select.Root>
  );
}
export function AppearanceControls({
  locale,
  pathname,
  initialTheme,
}: {
  locale: string;
  pathname: string;
  initialTheme?: string;
}) {
  const t = uiCopy(locale);
  const [theme, setTheme] = useState(initialTheme ?? 'system');
  useEffect(() => {
    let value = initialTheme ?? 'system';
    if (!initialTheme) {
      try {
        const stored = localStorage.getItem('saha-theme');
        if (stored === 'light' || stored === 'dark') value = stored;
      } catch {
        /* Optional persistence. */
      }
    }
    document.documentElement.dataset.theme = value;
    document.cookie = `saha-theme=${value}; Path=/; SameSite=Lax; Max-Age=31536000`;
    queueMicrotask(() => setTheme(value));
  }, [initialTheme]);
  function chooseTheme(value: string) {
    setTheme(value);
    document.cookie = `saha-theme=${value}; Path=/; SameSite=Lax; Max-Age=31536000`;
    document.documentElement.dataset.theme = value;
    try {
      localStorage.setItem('saha-theme', value);
    } catch {}
  }
  return (
    <nav className="appearance-controls" aria-label={t.appearance}>
      <CustomSelect
        compact
        label={t.language}
        value={locale}
        icon="globe"
        dir={locale === 'ar' ? 'rtl' : 'ltr'}
        options={[
          { value: 'en', label: 'English' },
          { value: 'tr', label: 'Türkçe' },
          { value: 'ar', label: 'العربية' },
        ]}
        onValueChange={(value) => {
          document.cookie = `saha-locale=${value}; Path=/; SameSite=Lax`;
          window.location.assign(
            pathname.replace(/^\/(ar|tr|en)(?=\/|$)/, `/${value}`),
          );
        }}
      />
      <CustomSelect
        compact
        label={t.appearance}
        value={theme}
        icon={
          theme === 'system' ? 'monitor' : theme === 'dark' ? 'moon' : 'sun'
        }
        dir={locale === 'ar' ? 'rtl' : 'ltr'}
        options={[
          { value: 'system', label: t.system, icon: 'monitor' },
          { value: 'light', label: t.light, icon: 'sun' },
          { value: 'dark', label: t.dark, icon: 'moon' },
        ]}
        onValueChange={chooseTheme}
      />
    </nav>
  );
}
export function WebFrame({
  locale,
  admin = false,
  pathname,
  initialTheme,
  accountEmail,
  children,
}: {
  locale: string;
  admin?: boolean;
  pathname: string;
  initialTheme?: string;
  accountEmail?: string;
  children: React.ReactNode;
}) {
  const t = uiCopy(locale);
  const isDashboard = admin
    ? /^\/(en|tr|ar)\/admin(?:\/|$)/.test(pathname) &&
      !/^\/(en|tr|ar)\/admin\/(login|reset-password)(?:\/|$)/.test(pathname)
    : /^\/(en|tr|ar)\/dashboard(?:\/|$)/.test(pathname);
  const localized = (en: string, tr: string, ar: string) =>
    ({ en, tr, ar })[locale as 'en' | 'tr' | 'ar'] ?? en;
  const ownerGroups = [
    {
      label: localized('Dashboard', 'Kontrol paneli', 'لوحة التحكم'),
      links: [
        { href: `/${locale}/dashboard`, label: t.overview, icon: 'grid' },
      ],
    },
    {
      label: localized('Operations', 'Operasyonlar', 'العمليات'),
      links: [
        {
          href: `/${locale}/dashboard/bookings`,
          label: t.bookings,
          icon: 'calendar',
        },
        {
          href: `/${locale}/dashboard/bookings#availability`,
          label: t.availability,
          icon: 'clock',
        },
        {
          href: `/${locale}/dashboard/bookings#receipts`,
          label: t.receipts,
          icon: 'receipt',
        },
        {
          href: `/${locale}/dashboard/coming-soon?module=booking-changes`,
          label: localized(
            'Booking changes',
            'Rezervasyon değişiklikleri',
            'تعديلات الحجوزات',
          ),
          icon: 'list',
        },
        {
          href: `/${locale}/dashboard/bookings#manual-booking`,
          label: localized(
            'Manual bookings',
            'Manuel rezervasyonlar',
            'الحجوزات اليدوية',
          ),
          icon: 'list',
        },
        {
          href: `/${locale}/dashboard/coming-soon?module=customers`,
          label: localized('Customers', 'Müşteriler', 'العملاء'),
          icon: 'users',
        },
      ],
    },
    {
      label: localized('Venue', 'Saha', 'الملعب'),
      links: [
        {
          href: `/${locale}/dashboard/coming-soon?module=my-venue`,
          label: localized('My Venue', 'Saham', 'ملعبي'),
          icon: 'pitch',
        },
        {
          href: `/${locale}/dashboard/coming-soon?module=photos`,
          label: localized(
            'Photos & Facilities',
            'Fotoğraflar ve olanaklar',
            'الصور والمرافق',
          ),
          icon: 'image',
        },
        {
          href: `/${locale}/dashboard/coming-soon?module=hours`,
          label: localized('Opening Hours', 'Çalışma saatleri', 'ساعات العمل'),
          icon: 'clock',
        },
        {
          href: `/${locale}/dashboard/coming-soon?module=pricing`,
          label: localized('Pricing', 'Fiyatlandırma', 'الأسعار'),
          icon: 'chart',
        },
      ],
    },
    {
      label: localized('Business', 'İşletme', 'الأعمال'),
      links: [
        {
          href: `/${locale}/dashboard/coming-soon?module=revenue`,
          label: localized(
            'Revenue & Reports',
            'Gelir ve raporlar',
            'الإيرادات والتقارير',
          ),
          icon: 'chart',
        },
        {
          href: `/${locale}/dashboard/coming-soon?module=subscription`,
          label: localized('Subscription', 'Abonelik', 'الاشتراك'),
          icon: 'credit',
        },
      ],
    },
    {
      label: localized('Account', 'Hesap', 'الحساب'),
      links: [
        {
          href: `/${locale}/dashboard/coming-soon?module=notifications`,
          label: localized('Notifications', 'Bildirimler', 'الإشعارات'),
          icon: 'bell',
        },
        {
          href: `/${locale}/dashboard/coming-soon?module=settings`,
          label: localized(
            'Settings & Support',
            'Ayarlar ve destek',
            'الإعدادات والدعم',
          ),
          icon: 'settings',
        },
      ],
    },
  ];
  const adminGroups = [
    {
      label: localized('Overview', 'Genel bakış', 'نظرة عامة'),
      links: [{ href: `/${locale}/admin`, label: t.overview, icon: 'grid' }],
    },
    {
      label: localized('Operations', 'Operasyonlar', 'العمليات'),
      links: [
        {
          href: `/${locale}/admin/applications`,
          label: localized(
            'Venue applications',
            'Saha başvuruları',
            'طلبات الملاعب',
          ),
          icon: 'list',
        },
        {
          href: `/${locale}/admin/venues`,
          label: localized('Venues', 'Sahalar', 'الملاعب'),
          icon: 'pitch',
        },
        {
          href: `/${locale}/admin/owners`,
          label: localized(
            'Venue owners',
            'Saha işletmecileri',
            'مالكو الملاعب',
          ),
          icon: 'users',
        },
        {
          href: `/${locale}/admin/coming-soon?module=customers`,
          label: localized('Customers', 'Müşteriler', 'العملاء'),
          icon: 'users',
        },
        {
          href: `/${locale}/admin/coming-soon?module=bookings`,
          label: localized('Bookings', 'Rezervasyonlar', 'الحجوزات'),
          icon: 'calendar',
        },
      ],
    },
    {
      label: localized('Business', 'İşletme', 'الأعمال'),
      links: [
        {
          href: `/${locale}/admin/coming-soon?module=subscriptions`,
          label: localized('Subscriptions', 'Abonelikler', 'الاشتراكات'),
          icon: 'credit',
        },
        {
          href: `/${locale}/admin/coming-soon?module=subscription-payments`,
          label: localized(
            'Subscription payments',
            'Abonelik ödemeleri',
            'مدفوعات الاشتراك',
          ),
          icon: 'receipt',
        },
      ],
    },
    {
      label: localized('Trust & Safety', 'Güven ve güvenlik', 'الثقة والسلامة'),
      links: [
        {
          href: `/${locale}/admin/coming-soon?module=disputes`,
          label: localized(
            'Disputes and refunds',
            'İtirazlar ve iadeler',
            'النزاعات والاسترداد',
          ),
          icon: 'shield',
        },
        {
          href: `/${locale}/admin/coming-soon?module=reviews`,
          label: localized('Reviews', 'Değerlendirmeler', 'التقييمات'),
          icon: 'check',
        },
      ],
    },
    {
      label: localized('Platform', 'Platform', 'المنصة'),
      links: [
        {
          href: `/${locale}/admin/coming-soon?module=notifications`,
          label: localized('Notifications', 'Bildirimler', 'الإشعارات'),
          icon: 'bell',
        },
        {
          href: `/${locale}/admin/coming-soon?module=analytics`,
          label: localized('Analytics', 'Analitik', 'التحليلات'),
          icon: 'chart',
        },
        {
          href: `/${locale}/admin/coming-soon?module=audit-logs`,
          label: localized('Audit logs', 'Denetim kayıtları', 'سجلات التدقيق'),
          icon: 'list',
        },
      ],
    },
    {
      label: localized('Configuration', 'Yapılandırma', 'الإعدادات'),
      links: [
        {
          href: `/${locale}/admin/markets-cities`,
          label: localized(
            'Markets and cities',
            'Pazarlar ve şehirler',
            'الأسواق والمدن',
          ),
          icon: 'map',
        },
        {
          href: `/${locale}/admin/security`,
          label: localized(
            'Settings and security',
            'Ayarlar ve güvenlik',
            'الإعدادات والأمان',
          ),
          icon: 'settings',
        },
      ],
    },
  ];
  const groups = admin ? adminGroups : ownerGroups;
  const titleMap = {
    en: {
      overview: 'Overview',
      bookings: 'Bookings',
      availability: 'Availability',
      receipts: 'Receipt reviews',
      applications: 'Applications',
      venues: 'Venues',
      owners: 'Owners',
      markets: 'Markets & Cities',
      security: 'Security settings',
      venue: 'Field details',
    },
    tr: {
      overview: 'Genel bakış',
      bookings: 'Rezervasyonlar',
      availability: 'Uygunluk',
      receipts: 'Ödeme makbuzları',
      applications: 'Başvurular',
      venues: 'Sahalar',
      owners: 'İşletmeciler',
      markets: 'Pazarlar ve şehirler',
      security: 'Güvenlik ayarları',
      venue: 'Saha ayrıntıları',
    },
    ar: {
      overview: 'نظرة عامة',
      bookings: 'الحجوزات',
      availability: 'التوفر',
      receipts: 'مراجعة الإيصالات',
      applications: 'الطلبات',
      venues: 'الملاعب',
      owners: 'المالكون',
      markets: 'الأسواق والمدن',
      security: 'إعدادات الأمان',
      venue: 'تفاصيل الملعب',
    },
  }[locale as 'en' | 'tr' | 'ar'] ?? {
    overview: 'Overview',
    bookings: 'Bookings',
    availability: 'Availability',
    receipts: 'Receipt reviews',
    applications: 'Applications',
    venues: 'Venues',
    owners: 'Owners',
    markets: 'Markets & Cities',
    security: 'Security settings',
    venue: 'Field details',
  };
  const title = pathname.includes('/bookings')
    ? pathname.includes('#availability')
      ? titleMap.availability
      : pathname.includes('#receipts')
        ? titleMap.receipts
        : titleMap.bookings
    : pathname.includes('/applications')
      ? titleMap.applications
      : pathname.includes('/security')
        ? titleMap.security
        : pathname.includes('/markets-cities')
          ? titleMap.markets
          : pathname.includes('/owners')
            ? titleMap.owners
            : pathname.includes('/venues')
              ? titleMap.venues
              : pathname.includes('/coming-soon')
                ? localized('Coming soon', 'Yakında', 'قريبًا')
                : pathname.endsWith('/admin')
                  ? titleMap.venues
                  : pathname.endsWith('/dashboard')
                    ? titleMap.overview
                  : titleMap.venue;
  const signOutHref = admin
    ? '/auth/sign-out'
    : `/auth/sign-out?next=/${locale}/login`;
  const navLabels = {
    en: {
      account: 'Account menu',
      signedInAs: 'Signed in as',
      notifications: 'Notifications',
      search: 'Search',
      searchHint: 'Search this workspace',
      signOut: 'Sign out',
      switchAccount: 'Switch account',
      workspace: admin ? 'Super Admin' : 'Venue Owner',
    },
    tr: {
      account: 'Hesap menüsü',
      signedInAs: 'Oturum açan hesap',
      notifications: 'Bildirimler',
      search: 'Ara',
      searchHint: 'Bu çalışma alanında ara',
      signOut: 'Çıkış yap',
      switchAccount: 'Hesap değiştir',
      workspace: admin ? 'Süper Yönetici' : 'Saha İşletmecisi',
    },
    ar: {
      account: 'قائمة الحساب',
      signedInAs: 'الحساب المسجل الدخول',
      notifications: 'الإشعارات',
      search: 'بحث',
      searchHint: 'ابحث في مساحة العمل',
      signOut: 'تسجيل الخروج',
      switchAccount: 'تبديل الحساب',
      workspace: admin ? 'المشرف الفائق' : 'مالك الملعب',
    },
  }[locale as 'en' | 'tr' | 'ar'] ?? {
    account: 'Account menu',
    signedInAs: 'Signed in as',
    notifications: 'Notifications',
    search: 'Search',
    searchHint: 'Search this workspace',
    signOut: 'Sign out',
    switchAccount: 'Switch account',
    workspace: admin ? 'Super Admin' : 'Venue Owner',
  };
  const [accountOpen, setAccountOpen] = useState(false);
  const [searchOpen, setSearchOpen] = useState(false);
  const [mobileNavOpen, setMobileNavOpen] = useState(false);
  const mobileShortcuts = admin
    ? [
        groups[0].links[0],
        groups[1].links[0],
        groups[1].links[1],
        groups[1].links[2],
      ]
    : [
        groups[0].links[0],
        groups[1].links[0],
        groups[2].links[0],
        groups[3].links[0],
      ];
  const mobileMenuLabel = localized(
    'More navigation',
    'Diğer menüler',
    'المزيد من التنقل',
  );
  return (
    <div
      className={
        isDashboard
          ? `workspace-frame dashboard-shell${admin ? ' admin-dashboard-shell' : ' owner-dashboard-shell'}`
          : 'public-frame'
      }
    >
      {isDashboard && (
        <div className="dashboard-sidebar-slot">
          <aside
            className="workspace-sidebar"
            aria-label={admin ? t.admin : t.owner}
          >
            <div className="dashboard-logo" aria-label="SAHA">
              <SahaPlayerIcon className="dashboard-player-mark" />
              <SahaWordmark
                className="dashboard-wordmark"
                width={164}
              />
            </div>
            <nav className="dashboard-nav">
              {groups.map((group) => (
                <div className="dashboard-nav-group" key={group.label}>
                  <span className="dashboard-nav-label">{group.label}</span>
                  {group.links.map((link) => {
                    const active = link.href.split(/[?#]/)[0] === pathname && !link.href.includes('?module=');
                    return (
                      <a
                        key={link.href}
                        href={link.href}
                        aria-current={active ? 'page' : undefined}
                        className={`sidebar-link ${active ? 'is-active' : ''}`}
                        aria-label={link.label}
                        title={link.label}
                      >
                        <Icon name={link.icon} />
                        <span>{link.label}</span>
                      </a>
                    );
                  })}
                </div>
              ))}
            </nav>
            <form
              className="dashboard-sidebar-logout"
              action={signOutHref}
              method="post"
            >
              <button
                className="sidebar-link"
                type="submit"
                aria-label={navLabels.signOut}
                title={navLabels.signOut}
              >
                <Icon name="logout" />
                <span>{navLabels.signOut}</span>
              </button>
            </form>
          </aside>
        </div>
      )}
      {isDashboard && (
        <>
          <nav
            className="dashboard-mobile-bar"
            aria-label={admin ? t.admin : t.owner}
          >
            {mobileShortcuts.map((link) => (
              <a
                key={link.href}
                href={link.href}
                className="sidebar-link"
                aria-current={
                  link.href.split(/[?#]/)[0] === pathname && !link.href.includes('?module=') ? 'page' : undefined
                }
                aria-label={link.label}
                title={link.label}
              >
                <Icon name={link.icon} />
              </a>
            ))}
            <button
              type="button"
              className="sidebar-link dashboard-mobile-more"
              aria-label={mobileMenuLabel}
              aria-expanded={mobileNavOpen}
              onClick={() => setMobileNavOpen((open) => !open)}
            >
              <Icon name={mobileNavOpen ? 'close' : 'list'} />
            </button>
          </nav>
          {mobileNavOpen && (
            <nav
              className="dashboard-mobile-drawer"
              aria-label={mobileMenuLabel}
            >
              {groups.map((group) => (
                <section className="dashboard-nav-group" key={group.label}>
                  <strong className="dashboard-nav-label">{group.label}</strong>
                  {group.links.map((link) => {
                    const active = link.href.split(/[?#]/)[0] === pathname && !link.href.includes('?module=');
                    return (
                      <a
                        key={link.href}
                        href={link.href}
                        aria-current={active ? 'page' : undefined}
                        className={`sidebar-link ${active ? 'is-active' : ''}`}
                      >
                        <Icon name={link.icon} />
                        <span>{link.label}</span>
                      </a>
                    );
                  })}
                </section>
              ))}
            </nav>
          )}
        </>
      )}
      <div
        className={
          isDashboard ? 'workspace-body dashboard-workspace' : 'workspace-body'
        }
      >
        {isDashboard ? (
          <div className="dashboard-panel">
            <PageHeader
              title={title}
              actions={
                <>
                  <div
                    className={`dashboard-search ${searchOpen ? 'is-open' : ''}`}
                  >
                    <input
                      aria-label={navLabels.searchHint}
                      placeholder={navLabels.searchHint}
                      tabIndex={searchOpen ? 0 : -1}
                    />
                    <button
                      type="button"
                      className="dashboard-icon-button"
                      aria-label={navLabels.search}
                      aria-expanded={searchOpen}
                      onClick={() => setSearchOpen((open) => !open)}
                    >
                      <Icon name="search" />
                    </button>
                  </div>
                  <button
                    type="button"
                    className="dashboard-icon-button dashboard-notifications"
                    aria-label={navLabels.notifications}
                  >
                    <Icon name="bell" />
                    <span className="dashboard-notification-dot" />
                  </button>
                  <div
                    className={`dashboard-account ${accountOpen ? 'is-open' : ''}`}
                  >
                    <button
                      type="button"
                      className="dashboard-account-trigger"
                      aria-label={navLabels.account}
                      aria-expanded={accountOpen}
                      onClick={() => setAccountOpen((open) => !open)}
                    >
                      <span className="dashboard-account-initials">
                        {admin ? 'SA' : 'VO'}
                      </span>
                      <span className="dashboard-account-name">
                        {navLabels.workspace}
                      </span>
                      <Icon name="chevron" />
                    </button>
                    {accountOpen && (
                      <div className="dashboard-account-menu">
                        {!admin && accountEmail && (
                          <div className="dashboard-account-identity">
                            <span>{navLabels.signedInAs}</span>
                            <strong dir="ltr">{accountEmail}</strong>
                          </div>
                        )}
                        <AppearanceControls
                          locale={locale}
                          pathname={pathname}
                          initialTheme={initialTheme}
                        />
                        <form action={signOutHref} method="post">
                          <button type="submit">
                            <Icon name="logout" />
                            {admin ? navLabels.signOut : navLabels.switchAccount}
                          </button>
                        </form>
                      </div>
                    )}
                  </div>
                </>
              }
            />
            <div className="dashboard-content">{children}</div>
          </div>
        ) : (
          <>
            <header className="web-topbar web-topbar-public">
              <Brand />
              <AppearanceControls
                locale={locale}
                pathname={pathname}
                initialTheme={initialTheme}
              />
            </header>
            {children}
          </>
        )}
      </div>
    </div>
  );
}
