import { isLocale, messages } from '@saha/localization';
import { notFound } from 'next/navigation';
import { Preferences } from './preferences';

export default async function Page({
  params,
}: {
  params: Promise<{ locale: string }>;
}) {
  const { locale } = await params;
  if (!isLocale(locale)) notFound();
  const copy = messages[locale];
  return (
    <main className="shell">
      <header className="topbar">
        <span className="brand">SAHA</span>
        <Preferences locale={locale} copy={copy} />
      </header>
      <section className="card">
        <p className="eyebrow">SAHA · OWNER</p>
        <h1>{copy.ownerTitle}</h1>
        <p>{copy.foundation}</p>
        <p className="muted">{copy.noData}</p>
      </section>
    </main>
  );
}
