import { cookies } from 'next/headers';
import { isLocale, localeDirection, locales } from '@saha/localization';
import type { Metadata } from 'next';
import { notFound } from 'next/navigation';
import '../globals.css';
import { SiteFrame } from './preferences';
import { createSupabaseServerClient } from '../../lib/supabase/server';

export const metadata: Metadata = {
  title: 'SAHA | Field owner',
  description: 'SAHA football field management.',
  manifest: '/manifest.webmanifest',
  icons: {
    icon: [
      { url: '/icon.svg', type: 'image/svg+xml', media: '(prefers-color-scheme: light)' },
      { url: '/saha-icon-dark.svg', type: 'image/svg+xml', media: '(prefers-color-scheme: dark)' },
    ],
  },
};

export function generateStaticParams() {
  return locales.map((locale) => ({ locale }));
}

export default async function LocaleLayout({
  children,
  params,
}: Readonly<{
  children: React.ReactNode;
  params: Promise<{ locale: string }>;
}>) {
  const { locale } = await params;
  if (!isLocale(locale)) notFound();
  const supabase = await createSupabaseServerClient();
  const {
    data: { user },
  } = await supabase.auth.getUser();
  const cookieStore = await cookies();
  const savedTheme = (user?.id ? cookieStore.get(`saha-owner-theme-${user.id}`)?.value : undefined)
    ?? cookieStore.get('saha-theme')?.value;
  const initialTheme =
    savedTheme === 'light' || savedTheme === 'dark' || savedTheme === 'system'
      ? savedTheme
      : undefined;
  let pendingReceiptCount: number | null = null;
  if (user) {
    const { data: memberships } = await supabase
      .from('venue_memberships')
      .select('venue_id')
      .eq('user_id', user.id)
      .is('revoked_at', null);
    const venueIds = (memberships ?? []).map((membership) => membership.venue_id);
    if (venueIds.length > 0) {
      const { count, error } = await supabase
        .from('booking_receipts')
        .select('id,bookings!inner(venue_id)', { count: 'exact', head: true })
        .eq('review_status', 'pending')
        .in('bookings.venue_id', venueIds);
      if (!error) pendingReceiptCount = count;
    }
  }
  return (
    <html
      lang={locale}
      dir={localeDirection(locale)}
      data-theme={initialTheme ?? 'system'}
      suppressHydrationWarning
    >
      <body>
        <SiteFrame
          locale={locale}
          initialTheme={initialTheme}
          accountEmail={user?.email ?? user?.phone ?? '—'}
          accountId={user?.id}
          pendingReceiptCount={pendingReceiptCount}
        >
          {children}
        </SiteFrame>
      </body>
    </html>
  );
}
