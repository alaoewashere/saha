import dictionary from './reference-translations.json';
import type { OwnerLocale } from './owner-context';

export function refText(locale: OwnerLocale, english: string): string {
  if (locale === 'en') return english;
  return (dictionary[locale] as Record<string, string>)[english] ?? english;
}

export const label = (locale: OwnerLocale, key: string) => refText(locale, key);
