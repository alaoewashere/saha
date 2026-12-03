import { cookies } from 'next/headers';
import { isLocale, localeDirection, locales } from '@saha/localization';
import type { Metadata } from 'next';
import { notFound } from 'next/navigation';
import '../globals.css';
import { SiteFrame } from './preferences';

export const metadata: Metadata = {
  title: 'SAHA | Administration',
  description: 'SAHA football field operations.',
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
  const savedTheme = (await cookies()).get('saha-theme')?.value;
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
        <SiteFrame locale={locale} initialTheme={initialTheme}>
          {children}
        </SiteFrame>
      </body>
    </html>
  );
}
