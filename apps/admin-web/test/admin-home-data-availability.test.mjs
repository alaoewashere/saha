import test from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';

const page = readFileSync(new URL('../app/[locale]/admin/(protected)/page.tsx', import.meta.url), 'utf8');

test('optional payment and refund failures do not blank core admin home data or become false zeroes', () => {
  assert.match(page, /const failedCoreQueries = \(\[/);
  assert.doesNotMatch(page, /const hasError = \[waiting, totalFields, liveFields, cities, memberships, latest, paymentProofs, refunds\]/);
  assert.match(page, /paymentProofs\.error \? null :/);
  assert.match(page, /refunds\.error \? null :/);
  assert.match(page, /unavailableQueues\.length === 0 && paymentCount === 0 && refundCount === 0/);
  assert.match(page, /review_queues_unavailable/);
});

test('queue unavailability is stated in English, Turkish, and Arabic', () => {
  assert.match(page, /Payment and refund counts are temporarily unavailable/);
  assert.match(page, /Ödeme ve iade sayıları geçici olarak kullanılamıyor/);
  assert.match(page, /أعداد المدفوعات والاستردادات غير متاحة مؤقتًا/);
});
