'use client';

import { locales, messages, type Locale } from '@saha/localization';
import { useRouter } from 'next/navigation';
import { useEffect, useState } from 'react';

type Theme = 'system' | 'light' | 'dark';

export function Preferences({
  locale,
  copy,
}: {
  locale: Locale;
  copy: (typeof messages)[Locale];
}) {
  const router = useRouter();
  const [theme, setTheme] = useState<Theme>('system');

  useEffect(() => {
    const saved = localStorage.getItem('saha-theme');
    queueMicrotask(() =>
      setTheme(saved === 'light' || saved === 'dark' ? saved : 'system'),
    );
  }, []);

  useEffect(() => {
    document.documentElement.dataset.theme = theme;
    localStorage.setItem('saha-theme', theme);
  }, [theme]);

  return (
    <nav className="preferences" aria-label="Preferences">
      <label>
        <span>{copy.language}</span>
        <select
          value={locale}
          onChange={(event) => {
            document.cookie = `saha-locale=${event.target.value}; Path=/; SameSite=Lax`;
            router.push(`/${event.target.value}`);
          }}
        >
          {locales.map((option) => (
            <option key={option} value={option}>
              {option.toUpperCase()}
            </option>
          ))}
        </select>
      </label>
      <label>
        <span>{copy.theme}</span>
        <select
          value={theme}
          onChange={(event) => setTheme(event.target.value as Theme)}
        >
          <option value="system">{copy.system}</option>
          <option value="light">{copy.light}</option>
          <option value="dark">{copy.dark}</option>
        </select>
      </label>
    </nav>
  );
}
