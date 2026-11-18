import assert from 'node:assert/strict';
import test from 'node:test';
import {
  isLocale,
  localeDirection,
  messages,
  preferredLocale,
} from '../src/index.ts';

test('all supported locales have the same foundation keys', () => {
  const baseline = Object.keys(messages.en).sort();
  for (const locale of ['ar', 'tr', 'en']) {
    assert.deepEqual(Object.keys(messages[locale]).sort(), baseline);
    assert.equal(isLocale(locale), true);
  }
});

test('Arabic uses RTL and unsupported language falls back to English', () => {
  assert.equal(localeDirection('ar'), 'rtl');
  assert.equal(localeDirection('tr'), 'ltr');
  assert.equal(preferredLocale('fr-FR,ar;q=0.9,en;q=0.8'), 'ar');
  assert.equal(preferredLocale('fr-FR'), 'en');
});
