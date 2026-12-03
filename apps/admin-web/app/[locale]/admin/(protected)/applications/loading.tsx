'use client';

import { isLocale } from '@saha/localization';
import { useParams } from 'next/navigation';

const labels = {
  en: 'Loading venue applications',
  tr: 'Saha başvuruları yükleniyor',
  ar: 'جارٍ تحميل طلبات الملاعب',
};

export default function ApplicationsLoading() {
  const params = useParams<{ locale: string }>();
  const locale = isLocale(params.locale) ? params.locale : 'en';
  return (
    <main
      className="shell admin-applications admin-applications-skeleton"
      aria-busy="true"
    >
      <p className="sr-only" role="status">
        {labels[locale]}
      </p>
      <div className="admin-skeleton-line admin-skeleton-back" />
      <div className="admin-skeleton-heading">
        <div className="admin-skeleton-line admin-skeleton-eyebrow" />
        <div className="admin-skeleton-line admin-skeleton-title" />
        <div className="admin-skeleton-line admin-skeleton-subtitle" />
      </div>
      <div className="admin-applications-stats" aria-hidden="true">
        {Array.from({ length: 5 }, (_, index) => (
          <div
            className="admin-skeleton-card admin-skeleton-stat"
            key={index}
          />
        ))}
      </div>
      <div
        className="admin-skeleton-card admin-skeleton-toolbar"
        aria-hidden="true"
      />
      <div className="admin-applications-list" aria-hidden="true">
        {Array.from({ length: 4 }, (_, index) => (
          <div
            className="admin-skeleton-card admin-skeleton-application"
            key={index}
          />
        ))}
      </div>
    </main>
  );
}
