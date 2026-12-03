import assert from 'node:assert/strict';
import test from 'node:test';
import { readFileSync } from 'node:fs';
const read = path => readFileSync(new URL(path, import.meta.url), 'utf8');

test('booking reference copy is translated and availability uses the authoritative function', () => {
  const dictionary = JSON.parse(read('../../apps/owner-web/app/[locale]/dashboard/reference-translations.json'));
  for (const locale of ['ar', 'tr']) {
    assert.ok(Object.keys(dictionary[locale]).length > 80);
    for (const key of ['Bookings', 'Free', 'Close this hour', 'Open it again', 'Paid and confirmed'])
      assert.ok(dictionary[locale][key]);
  }
  assert.match(read('../../apps/owner-web/app/[locale]/dashboard/bookings/page.tsx'), /browse_venue_slots/);
  assert.match(read('../../apps/owner-web/app/[locale]/dashboard/bookings/slot-action.ts'), /owner_create_manual_booking/);
});
