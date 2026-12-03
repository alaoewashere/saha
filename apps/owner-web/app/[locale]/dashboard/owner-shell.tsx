'use client';

import Link from 'next/link';
import { usePathname, useRouter } from 'next/navigation';
import { useEffect, useState } from 'react';
import { SahaWordmark } from '@saha/ui';
import { createSupabaseBrowserClient } from '../../../lib/supabase/browser';

type Locale = 'en' | 'tr' | 'ar';
type NavKey = 'home' | 'bookings' | 'payments' | 'field' | 'money' | 'more';

const labels: Record<Locale, Record<NavKey, string>> = {
  en: { home: 'Home', bookings: 'Bookings', payments: 'Payments', field: 'My field', money: 'Money', more: 'More' },
  tr: { home: 'Ana sayfa', bookings: 'Rezervasyonlar', payments: 'Ödemeler', field: 'Saham', money: 'Para', more: 'Daha fazla' },
  ar: { home: 'الرئيسية', bookings: 'الحجوزات', payments: 'الدفعات', field: 'ملعبي', money: 'الأموال', more: 'المزيد' },
};

const paths: Record<NavKey, string> = {
  home: '',
  bookings: '/bookings',
  payments: '/payments',
  field: '/field',
  money: '/money',
  more: '/more',
};

const iconPaths: Record<NavKey, React.ReactNode> = {
  home: <><path d="M3 11 12 3l9 8v9a1 1 0 0 1-1 1h-5v-6H9v6H4a1 1 0 0 1-1-1z" /></>,
  bookings: <><rect x="3" y="5" width="18" height="16" rx="3" /><path d="M8 3v4M16 3v4M3 10h18" /></>,
  payments: <><path d="M6 3h12v18l-3-2-3 2-3-2-3 2z" /><path d="M9 8h6M9 12h6" /></>,
  field: <><rect x="3" y="5" width="18" height="14" rx="3" /><path d="M12 5v14" /><circle cx="12" cy="12" r="3" /></>,
  money: <><rect x="2" y="5" width="20" height="14" rx="3" /><path d="M2 10h20" /></>,
  more: <><circle cx="5" cy="12" r="1" /><circle cx="12" cy="12" r="1" /><circle cx="19" cy="12" r="1" /></>,
};

const navKeys: NavKey[] = ['home', 'bookings', 'payments', 'field', 'money', 'more'];

export function OwnerShell({ locale, initialTheme, accountId, pendingReceiptCount, previewScreen, children }: { locale: string; initialTheme?: string; accountId?: string; pendingReceiptCount?: number | null; previewScreen?: NavKey; children: React.ReactNode }) {
  const language = (locale === 'ar' || locale === 'tr' ? locale : 'en') as Locale;
  const pathname = usePathname();
  const router = useRouter();
  const [theme, setTheme] = useState(initialTheme ?? 'system');
  useEffect(() => {
    let saved = initialTheme ?? 'system';
    try { saved = (accountId ? localStorage.getItem(`saha-owner-theme-${accountId}`) : null) ?? saved; } catch { /* Storage can be unavailable. */ }
    if (saved === 'light' || saved === 'dark' || saved === 'system') {
      document.documentElement.dataset.theme = saved;
      queueMicrotask(() => setTheme(saved));
    }
  }, [initialTheme, accountId]);
  const [liveReceiptCount, setLiveReceiptCount] = useState<number | null>(pendingReceiptCount ?? null);
  useEffect(() => {
    if (!accountId) return;
    let current = true;
    const client = createSupabaseBrowserClient();
    async function loadReceiptCount() {
      const { data: memberships, error: membershipError } = await client
        .from('venue_memberships')
        .select('venue_id')
        .eq('user_id', accountId)
        .is('revoked_at', null);
      const venueIds = (memberships ?? []).map((membership) => membership.venue_id);
      if (membershipError || venueIds.length === 0) {
        if (current) setLiveReceiptCount(membershipError ? null : 0);
        return;
      }
      const { count, error } = await client
        .from('booking_receipts')
        .select('id,bookings!inner(venue_id)', { count: 'exact', head: true })
        .eq('review_status', 'pending')
        .in('bookings.venue_id', venueIds);
      if (current && !error) setLiveReceiptCount(count ?? 0);
    }
    void loadReceiptCount().catch(() => {
      if (current) setLiveReceiptCount(null);
    });
    return () => { current = false; };
  }, [accountId, pathname]);
  useEffect(() => {
    const listener = (event: Event) => {
      const value = (event as CustomEvent<string>).detail;
      if (value !== 'light' && value !== 'dark' && value !== 'system') return;
      setTheme(value);
      document.documentElement.dataset.theme = value;
      document.cookie = `saha-theme=${value}; Path=/; SameSite=Lax; Max-Age=31536000`;
      if (accountId) {
        document.cookie = `saha-owner-theme-${accountId}=${value}; Path=/; SameSite=Lax; Max-Age=31536000`;
        try { localStorage.setItem(`saha-owner-theme-${accountId}`, value); } catch { /* Cookie persists. */ }
      }
    };
    window.addEventListener('saha-owner-theme', listener);
    return () => window.removeEventListener('saha-owner-theme', listener);
  }, [accountId]);

  const base = `/${language}/dashboard`;
  const current: NavKey = previewScreen ?? (pathname.endsWith('/bookings') ? 'bookings' : pathname.endsWith('/payments') ? 'payments' : pathname.endsWith('/field') ? 'field' : pathname.endsWith('/money') ? 'money' : pathname.endsWith('/more') ? 'more' : 'home');

  function cycleTheme() {
    const next = theme === 'system' ? 'light' : theme === 'light' ? 'dark' : 'system';
    setTheme(next);
    document.documentElement.dataset.theme = next;
    document.cookie = `saha-theme=${next}; Path=/; SameSite=Lax; Max-Age=31536000`;
    if (accountId) document.cookie = `saha-owner-theme-${accountId}=${next}; Path=/; SameSite=Lax; Max-Age=31536000`;
    try { localStorage.setItem(accountId ? `saha-owner-theme-${accountId}` : 'saha-theme', next); } catch { /* Cookie still persists the choice. */ }
  }
  function nextLanguage(): Locale {
    return language === 'en' ? 'ar' : language === 'ar' ? 'tr' : 'en';
  }
  function prefetchNextLanguage() {
    const next = nextLanguage();
    router.prefetch(`${pathname.replace(/^\/(en|tr|ar)(?=\/|$)/, `/${next}`)}${window.location.search}`);
  }
  function cycleLanguage() {
    const next = nextLanguage();
    document.cookie = `saha-locale=${next}; Path=/; SameSite=Lax; Max-Age=31536000`;
    const nextPath = `${pathname.replace(/^\/(en|tr|ar)(?=\/|$)/, `/${next}`)}${window.location.search}${window.location.hash}`;
    router.prefetch(nextPath);
    router.push(nextPath);
  }

  return <div className="owner-new-shell" dir={language === 'ar' ? 'rtl' : 'ltr'}>
    <nav className="owner-new-nav" aria-label={language === 'ar' ? 'التنقل الرئيسي' : language === 'tr' ? 'Ana menü' : 'Main navigation'}>
      <Link className="owner-new-logo" href={base} prefetch aria-label="SAHA home"><SahaWordmark className="owner-new-logo-lockup" width={120} withLatin /></Link>
      {navKeys.map((key) => <Link
        key={key}
        className={`owner-new-nav-item${current === key ? ' is-active' : ''}`}
        href={`${base}${paths[key]}`}
        prefetch
        aria-current={current === key ? 'page' : undefined}
      ><svg viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2" strokeLinecap="round" strokeLinejoin="round" aria-hidden="true">{iconPaths[key]}</svg><span>{labels[language][key]}</span>{key === 'payments' && liveReceiptCount != null && liveReceiptCount > 0 ? <b className="owner-new-nav-count" aria-label={`${liveReceiptCount} ${labels[language].payments}`}>{liveReceiptCount}</b> : null}</Link>)}
    </nav>
    <div className="owner-new-panel">
      <div className="owner-new-tools">
        <button type="button" onClick={cycleLanguage} onPointerEnter={prefetchNextLanguage} onFocus={prefetchNextLanguage} aria-label={language === 'ar' ? 'تغيير اللغة' : language === 'tr' ? 'Dili değiştir' : 'Change language'} title="English → العربية → Türkçe"><span aria-hidden="true">{language === 'en' ? 'ع' : language === 'ar' ? 'TR' : 'EN'}</span></button>
        <button type="button" onClick={cycleTheme} aria-label={language === 'ar' ? 'تغيير المظهر' : language === 'tr' ? 'Temayı değiştir' : 'Change theme'} title={theme === 'system' ? 'System' : theme === 'light' ? 'Light' : 'Dark'}><span aria-hidden="true">◐</span></button>
        <Link href={`${base}/payments`} prefetch aria-label={language === 'ar' ? 'مراجعة الدفعات' : language === 'tr' ? 'Ödemeleri incele' : 'Review payments'}><span aria-hidden="true">🔔</span></Link>
      </div>
      {children}
    </div>
  </div>;
}
