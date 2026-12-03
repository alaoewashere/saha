import test from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';

const read = (path) => readFileSync(new URL(path, import.meta.url), 'utf8');
const migration = read('../../../supabase/migrations/20261130160000_super_admin_operations.sql');

const adminRpcs = [
  'admin_list_bookings', 'admin_decide_booking', 'admin_list_customers',
  'admin_set_customer_suspension', 'admin_list_subscriptions', 'admin_extend_trial',
  'admin_create_refund_case', 'admin_list_refund_cases', 'admin_decide_refund_case',
  'admin_open_booking_dispute', 'admin_list_booking_disputes', 'admin_resolve_booking_dispute',
  'admin_list_reviews', 'admin_set_review_visibility', 'admin_list_notifications',
  'admin_mark_notification_read', 'admin_list_audit_events',
];

function functionBody(name) {
  const start = migration.indexOf(`CREATE FUNCTION public.${name}(`);
  assert.notEqual(start, -1, `missing ${name}`);
  const end = migration.indexOf('$$;', start);
  assert.notEqual(end, -1, `unterminated ${name}`);
  return migration.slice(start, end + 3);
}

test('Super Admin RPCs check the current actor, pin search_path, and deny public execution', () => {
  for (const name of adminRpcs) {
    const source = functionBody(name);
    assert.match(source, /SECURITY DEFINER/);
    assert.match(source, /SET search_path = ''/);
    assert.match(source, /auth\.uid\(\)/);
    assert.match(source, /app_private\.is_super_admin\(\)/);
    assert.match(migration, new RegExp(`REVOKE ALL ON FUNCTION public\\.${name}\\([^;]+ FROM PUBLIC,anon,service_role;`));
    assert.match(migration, new RegExp(`GRANT EXECUTE ON FUNCTION public\\.${name}\\([^;]+ TO authenticated;`));
  }
});

test('business mutations audit in the same transaction and redact operator reasons', () => {
  const mutations = ['admin_decide_booking', 'admin_set_customer_suspension', 'admin_extend_trial',
    'admin_create_refund_case', 'admin_decide_refund_case', 'admin_open_booking_dispute',
    'admin_resolve_booking_dispute', 'admin_set_review_visibility'];
  for (const name of mutations) assert.match(functionBody(name), /INSERT INTO public\.audit_events/);
  assert.match(migration, /CREATE FUNCTION app_private\.safe_admin_text\(p_text text\)/);
  assert.match(functionBody('admin_list_audit_events'), /app_private\.safe_admin_text\(a\.reason\)/);
  assert.match(functionBody('admin_extend_trial'), /interval '7 days'/);
});

test('new private records use RLS and analytics remain grouped by currency and market', () => {
  for (const table of ['customer_suspensions', 'refund_cases', 'booking_disputes', 'venue_reviews', 'admin_notifications']) {
    assert.match(migration, new RegExp(`ALTER TABLE public\\.${table} ENABLE ROW LEVEL SECURITY`));
  }
  assert.match(migration, /CREATE VIEW public\.admin_market_booking_analytics WITH \(security_invoker=true\)/);
  assert.match(migration, /GROUP BY b\.market_id,b\.currency_code/);
  assert.match(migration, /CREATE VIEW public\.admin_market_subscription_analytics WITH \(security_invoker=true\)/);
  assert.match(migration, /USING\(market_id,currency_code\)/);
});

test('requested admin screens call their backend workflows and keep the existing sign-in flow', () => {
  const bookings = read('../app/[locale]/admin/(protected)/bookings/page.tsx');
  const customers = read('../app/[locale]/admin/(protected)/people/page.tsx');
  const support = read('../app/[locale]/admin/(protected)/support/page.tsx');
  const notifications = read('../app/[locale]/admin/(protected)/notifications/page.tsx');
  const reports = read('../app/[locale]/admin/(protected)/reports/page.tsx');
  const money = read('../app/[locale]/admin/(protected)/money/page.tsx');
  const login = read('../app/[locale]/admin/login/sign-in.tsx');
  for (const [source, rpc] of [[bookings,'admin_list_bookings'],[bookings,'admin_create_refund_case'],[customers,'admin_list_customers'],
    [customers,'admin_set_customer_suspension'],[support,'admin_list_refund_cases'],[support,'admin_list_booking_disputes'],
    [support,'admin_list_reviews'],[notifications,'admin_list_notifications'],[reports,'admin_market_booking_analytics'],
    [reports,'admin_list_audit_events'],[money,'admin_list_subscriptions'],[money,'admin_extend_trial']]) assert.ok(source.includes(rpc), `screen does not call ${rpc}`);
  assert.match(login, /signInWithPassword/);
  assert.match(login, /\/api\/admin\/access-codes\/bootstrap/);
  assert.match(login, /\/api\/admin\/access-codes\/verify/);
  assert.doesNotMatch(login, /AAL2|TOTP/);
});
