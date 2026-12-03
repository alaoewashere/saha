'use client';

import Link from 'next/link';
import { usePathname } from 'next/navigation';
import { useEffect, useMemo, useState } from 'react';
import { Icon, SahaWordmark } from '@saha/ui';
import { adminDashboardMessages, type AdminDashboardLocale } from '../lib/admin-dashboard-messages';
import { createSupabaseBrowserClient } from '../lib/supabase/browser';

type NavKey = 'home' | 'applications' | 'fields' | 'bookings' | 'people' | 'money' | 'support' | 'reports' | 'settings';

const navItems: { key: NavKey; href: string; icon: string }[] = [
  { key: 'home', href: '', icon: 'home' },
  { key: 'applications', href: '/applications', icon: 'list' },
  { key: 'fields', href: '/venues', icon: 'pitch' },
  { key: 'bookings', href: '/bookings', icon: 'calendar' },
  { key: 'people', href: '/people', icon: 'users' },
  { key: 'money', href: '/money', icon: 'credit' },
  { key: 'support', href: '/support', icon: 'shield' },
  { key: 'reports', href: '/reports', icon: 'chart' },
  { key: 'settings', href: '/settings', icon: 'settings' },
];

const coreMobile: NavKey[] = ['home', 'applications', 'fields', 'bookings'];
const moreMobile: NavKey[] = ['people', 'money', 'support', 'reports', 'settings'];

function getActiveKey(pathname: string): NavKey {
  if (pathname.includes('/applications')) return 'applications';
  if (pathname.includes('/venues')) return 'fields';
  if (pathname.includes('/bookings')) return 'bookings';
  if (pathname.includes('/owners') || pathname.includes('/people')) return 'people';
  if (pathname.includes('/money')) return 'money';
  if (pathname.includes('/support')) return 'support';
  if (pathname.includes('/reports') || pathname.includes('/notifications')) return 'reports';
  if (pathname.includes('/settings') || pathname.includes('/markets-cities') || pathname.includes('/security')) return 'settings';
  return 'home';
}

function pageHeading(pathname: string, locale: AdminDashboardLocale) {
  const copy = adminDashboardMessages[locale];
  const key = getActiveKey(pathname);
  if (pathname.includes('/notifications')) return { title: copy.notifications, helper: copy.helper.reports };
  if (key === 'home') {
    const hour = new Date().getHours();
    const greeting = hour < 12 ? copy.goodMorning : hour < 18 ? copy.goodAfternoon : copy.goodEvening;
    const date = new Intl.DateTimeFormat(locale === 'en' ? 'en-GB' : locale, { weekday: 'long', day: 'numeric', month: 'long' }).format(new Date());
    return { title: `${greeting}, Admin`, helper: date };
  }
  return { title: copy.nav[key], helper: copy.helper[key] };
}

function DashboardLink({
  locale,
  item,
  active,
  count,
  compact = false,
  onClick,
}: {
  locale: AdminDashboardLocale;
  item: (typeof navItems)[number];
  active: boolean;
  count?: number | null;
  compact?: boolean;
  onClick?: () => void;
}) {
  const copy = adminDashboardMessages[locale];
  const label = copy.nav[item.key];
  return (
    <Link
      href={`/${locale}/admin${item.href}`}
      prefetch
      className={`admin-nav-link${active ? ' is-active' : ''}${compact ? ' is-compact' : ''}`}
      aria-current={active ? 'page' : undefined}
      onClick={onClick}
    >
      <Icon name={item.icon} />
      <span>{label}</span>
      {count !== undefined && count !== null && count > 0 && (
        <span className="admin-nav-count" aria-label={copy.waitingCount(count)}>{count}</span>
      )}
    </Link>
  );
}

export function AdminDashboardShell({
  locale: rawLocale,
  initialTheme = 'system',
  children,
  applicationCount,
  paymentCount,
}: {
  locale: string;
  initialTheme?: 'system' | 'light' | 'dark';
  children: React.ReactNode;
  applicationCount?: number | null;
  paymentCount?: number | null;
}) {
  const locale = (['en', 'tr', 'ar'].includes(rawLocale) ? rawLocale : 'en') as AdminDashboardLocale;
  const copy = adminDashboardMessages[locale];
  const pathname = usePathname();
  const active = getActiveKey(pathname);
  const [moreOpen, setMoreOpen] = useState(false);
  const [languageOpen, setLanguageOpen] = useState(false);
  const [theme, setTheme] = useState<'system' | 'light' | 'dark'>(initialTheme);
  const [liveApplicationCount, setLiveApplicationCount] = useState<number | null>(applicationCount ?? null);
  const [livePaymentCount, setLivePaymentCount] = useState<number | null>(paymentCount ?? null);
  const heading = useMemo(() => pageHeading(pathname, locale), [pathname, locale]);
  const counts: Partial<Record<NavKey, number | null>> = {
    applications: liveApplicationCount,
    money: livePaymentCount,
  };

  useEffect(() => {
    if (applicationCount != null && paymentCount != null) return;
    let current = true;
    const client = createSupabaseBrowserClient();
    void Promise.all([
      client.from('venue_applications').select('id', { count: 'exact', head: true }).eq('status', 'submitted'),
      client.rpc('admin_list_subscription_payment_proofs'),
    ]).then(([applications, proofs]) => {
      if (!current) return;
      if (!applications.error) setLiveApplicationCount(applications.count ?? 0);
      if (!proofs.error) {
        setLivePaymentCount((proofs.data ?? []).filter((proof: { status?: string }) => proof.status === 'pending').length);
      }
    }).catch(() => undefined);
    return () => { current = false; };
  }, [applicationCount, paymentCount]);

  useEffect(() => {
    if (!moreOpen && !languageOpen) return;
    const onKeyDown = (event: KeyboardEvent) => {
      if (event.key === 'Escape') {
        setMoreOpen(false);
        setLanguageOpen(false);
      }
    };
    window.addEventListener('keydown', onKeyDown);
    return () => window.removeEventListener('keydown', onKeyDown);
  }, [moreOpen, languageOpen]);

  function cycleTheme() {
    const next = theme === 'system' ? 'light' : theme === 'light' ? 'dark' : 'system';
    setTheme(next);
    document.documentElement.dataset.theme = next;
    document.cookie = `saha-theme=${next}; Path=/; SameSite=Lax; Max-Age=31536000`;
    try { localStorage.setItem('saha-theme', next); } catch { /* Optional preference. */ }
  }

  const themeIcon = 'contrast';
  const themeLabel = theme === 'system' ? copy.systemTheme : theme === 'dark' ? copy.darkTheme : copy.lightTheme;

  return (
    <div className="admin-v2" dir={locale === 'ar' ? 'rtl' : 'ltr'}>
      <aside className="admin-sidebar" aria-label={copy.mainNavigation}>
        <Link className="admin-brand" href={`/${locale}/admin`} aria-label="SAHA home">
          <SahaWordmark className="admin-brand-wordmark" width={132} />
        </Link>
        <nav className="admin-desktop-nav" aria-label={copy.mainNavigation}>
          {navItems.map((item) => (
            <DashboardLink
              key={item.key}
              locale={locale}
              item={item}
              active={active === item.key}
              count={counts[item.key]}
            />
          ))}
        </nav>
        <form className="admin-sign-out" action="/auth/sign-out" method="post">
          <button className="admin-nav-link" type="submit">
            <Icon name="logout" /><span>{copy.signOut}</span>
          </button>
        </form>
      </aside>

      <section className="admin-panel" aria-label={copy.workspace}>
        <header className="admin-page-header">
          <div>
            <h1>{heading.title}</h1>
            <p>{heading.helper}</p>
          </div>
          <div className="admin-header-tools">
            <div className="admin-language-control">
              <button
                className="admin-icon-button admin-language-button"
                type="button"
                aria-label={copy.chooseLanguage}
                aria-expanded={languageOpen}
                onClick={() => setLanguageOpen((open) => !open)}
              >
                {locale.toUpperCase()}
              </button>
              {languageOpen && (
                <div className="admin-language-menu" role="group" aria-label={copy.chooseLanguage}>
                  {(['en', 'tr', 'ar'] as const).map((value) => (
                    <Link
                      key={value}
                      href={pathname.replace(/^\/(en|tr|ar)(?=\/|$)/, `/${value}`)}
                      prefetch
                      aria-current={value === locale ? 'true' : undefined}
                      onClick={() => setLanguageOpen(false)}
                    >
                      {value === 'en' ? 'English' : value === 'tr' ? 'Türkçe' : 'العربية'}
                    </Link>
                  ))}
                </div>
              )}
            </div>
            <button
              className="admin-icon-button"
              type="button"
              aria-label={`${copy.appearance}: ${themeLabel}`}
              title={`${copy.appearance}: ${themeLabel}`}
              onClick={cycleTheme}
            >
              <Icon name={themeIcon} />
            </button>
            <Link
              className="admin-icon-button admin-bell-button"
              href={`/${locale}/admin/notifications`}
              aria-label={copy.notifications}
              title={copy.notifications}
            >
              <span className="admin-bell-emoji" aria-hidden="true">🔔</span>
              {((applicationCount ?? 0) + (paymentCount ?? 0)) > 0 && <i aria-hidden="true" />}
            </Link>
          </div>
        </header>

        <div className="admin-page-content">{children}</div>
      </section>

      <nav className="admin-mobile-nav" aria-label={copy.mainNavigation}>
        {coreMobile.map((key) => {
          const item = navItems.find((candidate) => candidate.key === key)!;
          return <DashboardLink key={key} locale={locale} item={item} active={active === key} count={counts[key]} compact />;
        })}
        <button
          className={`admin-nav-link is-compact admin-more-trigger${moreMobile.includes(active) ? ' is-active' : ''}`}
          type="button"
          aria-expanded={moreOpen}
          aria-haspopup="dialog"
          onClick={() => setMoreOpen(true)}
        >
          <Icon name="menu" /><span>{copy.more}</span>
        </button>
      </nav>

      {moreOpen && (
        <div className="admin-sheet-backdrop" role="presentation" onMouseDown={(event) => event.target === event.currentTarget && setMoreOpen(false)}>
          <section className="admin-more-sheet" role="dialog" aria-modal="true" aria-labelledby="admin-more-title">
            <div className="admin-sheet-handle" aria-hidden="true" />
            <div className="admin-sheet-heading">
              <h2 id="admin-more-title">{copy.more}</h2>
              <button className="admin-icon-button" type="button" aria-label={copy.close} onClick={() => setMoreOpen(false)}><Icon name="close" /></button>
            </div>
            <nav aria-label={copy.moreNavigation}>
              {moreMobile.map((key) => {
                const item = navItems.find((candidate) => candidate.key === key)!;
                return <DashboardLink key={key} locale={locale} item={item} active={active === key} count={counts[key]} onClick={() => setMoreOpen(false)} />;
              })}
            </nav>
            <form action="/auth/sign-out" method="post">
              <button className="admin-nav-link" type="submit"><Icon name="logout" /><span>{copy.signOut}</span></button>
            </form>
          </section>
        </div>
      )}
    </div>
  );
}
