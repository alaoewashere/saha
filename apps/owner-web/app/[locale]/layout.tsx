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
    data: { session },
  } = await supabase.auth.getSession();
  // This session snapshot is used only for display and preference keys. Protected
  // dashboard routes still verify the user and active session on the server.
  const user = session?.user;
  const cookieStore = await cookies();
  const savedTheme = (user?.id ? cookieStore.get(`saha-owner-theme-${user.id}`)?.value : undefined)
    ?? cookieStore.get('saha-theme')?.value;
  const initialTheme =
    savedTheme === 'light' || savedTheme === 'dark' || savedTheme === 'system'
      ? savedTheme
      : undefined;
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
          pendingReceiptCount={null}
        >
          {children}
        </SiteFrame>
      </body>
    </html>
  );
}
