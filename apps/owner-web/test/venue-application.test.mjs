import test from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { parseMinorAmount } from '../lib/venue-application.mjs';

test('venue application prices become exact market minor units', () => {
  assert.equal(parseMinorAmount('1250', 'IQ'), 1250);
  assert.equal(parseMinorAmount('1250.5', 'TR'), 125050);
  assert.equal(parseMinorAmount('1250.05', 'TR'), 125005);
  assert.equal(parseMinorAmount('0.01', 'TR'), 1);
});

test('price input rejects invalid currency formats and unsafe values', () => {
  for (const [value, market] of [
    ['1.00', 'IQ'],
    ['1.234', 'TR'],
    ['1,25', 'TR'],
    ['-1', 'IQ'],
    ['0', 'IQ'],
    ['1', 'US'],
    ['999999999999.99', 'TR'],
  ])
    assert.equal(parseMinorAmount(value, market), null, `${market}:${value}`);
});

test('owner onboarding uses authenticated user context and the trusted submission RPC', () => {
  const action = readFileSync(
    new URL('../app/[locale]/(owner-onboarding)/onboarding/actions.ts', import.meta.url),
    'utf8',
  );
  const page = readFileSync(
    new URL('../app/[locale]/(owner-onboarding)/onboarding/page.tsx', import.meta.url),
    'utf8',
  );
  assert.match(action, /auth\.getUser\(\)/);
  assert.match(action, /owner_submit_venue_application_idempotent/);
  assert.match(action, /p_hourly_minor:\s*amount/);
  assert.doesNotMatch(
    action,
    /service_role|SUPABASE_SECRET_KEY|console\.(?:log|error)/,
  );
  assert.match(page, /markets/);
  assert.match(page, /cities/);
  assert.match(page, /isLocale/);
});
