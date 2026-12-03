import assert from 'node:assert/strict';
import test from 'node:test';
import { dashboardCopy } from '../../apps/owner-web/app/[locale]/dashboard/copy.ts';

test('active owner dashboard copy has the same translated keys and statuses', () => {
  const keys = Object.keys(dashboardCopy.en).sort();
  const statusKeys = Object.keys(dashboardCopy.en.status).sort();
  for (const locale of ['en', 'tr', 'ar']) {
    const translated = dashboardCopy[locale];
    assert.deepEqual(Object.keys(translated).sort(), keys);
    assert.deepEqual(Object.keys(translated.status).sort(), statusKeys);
    for (const [key, value] of Object.entries(translated))
      if (typeof value === 'string') assert.ok(value.trim(), `${locale}:${key}`);
  }
  assert.match(dashboardCopy.ar.bookingDataUnavailableTitle, /[\u0600-\u06FF]/);
  assert.match(dashboardCopy.ar.status.confirmed, /[\u0600-\u06FF]/);
});
