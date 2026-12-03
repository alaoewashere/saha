import { isLocale, messages } from '@saha/localization';
import { notFound } from 'next/navigation';
import Link from 'next/link';

export default async function Page({
  params,
}: {
  params: Promise<{ locale: string }>;
}) {
  const { locale } = await params;
  if (!isLocale(locale)) notFound();
  const copy = messages[locale];
  const links = {
    en: { login: 'Owner sign in', apply: 'Apply to list a field' },
    tr: { login: 'Sahip girişi', apply: 'Saha listeleme başvurusu' },
    ar: { login: 'دخول المالك', apply: 'قدّم لإضافة ملعب' },
  }[locale];
  return (
    <main className="shell" dir={locale === 'ar' ? 'rtl' : 'ltr'}>
      <section className="card">
        <p className="eyebrow">SAHA · OWNER</p>
        <h1>{copy.ownerTitle}</h1>
        <p>{copy.foundation}</p>
        <p className="muted">{copy.noData}</p>
        <div className="owner-home-actions">
          <Link className="primary-button" href={`/${locale}/login`}>
            {links.login}
          </Link>
          <Link
            className="secondary-button"
            href={`/${locale}/onboarding`}
          >
            {links.apply}
          </Link>
        </div>
      </section>
    </main>
  );
}
