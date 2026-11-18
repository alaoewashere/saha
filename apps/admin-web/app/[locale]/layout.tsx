import { isLocale, localeDirection, locales } from '@saha/localization';
import type { Metadata } from 'next';
import { notFound } from 'next/navigation';
import '../globals.css';

export const metadata: Metadata = { title: 'Saha | Administration' };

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
  return (
    <html lang={locale} dir={localeDirection(locale)}>
      <body>{children}</body>
    </html>
  );
}
