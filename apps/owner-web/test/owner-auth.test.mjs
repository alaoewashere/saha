import test from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
const read = path => readFileSync(new URL(path, import.meta.url), 'utf8');

test('owner sign-in offers localized email link and Google flows', () => {
  const form = read('../app/[locale]/login/owner-auth-form.tsx');
  for (const locale of ['en:', 'tr:', 'ar:']) assert.ok(form.includes(locale));
  assert.match(form, /signInWithOtp/);
  assert.match(form, /signInWithOAuth/);
  assert.match(form, /emailRedirectTo/);
  assert.match(form, /\/onboarding/);
  assert.doesNotMatch(form, /SUPABASE_SECRET_KEY|service_role/);
});

test('owner dashboard and onboarding check user identity and active session', () => {
  const dashboard = read('../app/[locale]/dashboard/layout.tsx');
  const onboarding = read('../app/[locale]/(owner-onboarding)/onboarding/page.tsx');
  assert.match(dashboard, /auth\.getUser\(\)/);
  assert.match(dashboard, /touch_current_session/);
  assert.match(dashboard, /venue_memberships/);
  assert.match(onboarding, /auth\.getUser\(\)/);
  assert.match(onboarding, /touch_current_session/);
});

test('callback only admits applicant onboarding without granting owner access', () => {
  const callback = read('../app/auth/callback/route.ts');
  assert.match(callback, /onboarding/);
  assert.match(callback, /touch_current_session/);
});

test('onboarding submission uses authenticated owner and trusted RPC', () => {
  const action = read('../app/[locale]/(owner-onboarding)/onboarding/actions.ts');
  assert.match(action, /auth\.getUser\(\)/);
  assert.match(action, /owner_submit_venue_application_idempotent/);
  assert.match(action, /p_hourly_minor: amount/);
  assert.doesNotMatch(action, /service_role|SUPABASE_SECRET_KEY/);
});
