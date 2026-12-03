import { createRequire } from 'node:module';
import { randomUUID, randomBytes } from 'node:crypto';
import { execFileSync } from 'node:child_process';
import { writeFile, readFile, mkdir, unlink } from 'node:fs/promises';
import { homedir } from 'node:os';
import { loadDevelopmentEnvFile } from '../auth-poc/harness.mjs';
const require = createRequire(
  new URL('../../apps/owner-web/package.json', import.meta.url),
);
const { createClient } = require('@supabase/supabase-js');
const { createServerClient } = require('@supabase/ssr');
const config = await loadDevelopmentEnvFile();
const ref = 'xnwjoevmzlnayxfyxwtr';
if (
  config.SUPABASE_URL !== `https://${ref}.supabase.co` ||
  (await readFile('supabase/.temp/project-ref', 'utf8')).trim() !== ref
)
  throw Error('Development target required');
const run = randomUUID();
const city = randomUUID(),
  venue = randomUUID();
const ids = [];
const receiptPaths = [];
let stage = 'create_users';
let cleanupOk = true;
let failed = false;
const dir = `${homedir()}/.saha/booking-smoke`;
await mkdir(dir, { recursive: true, mode: 0o700 });
const recovery = `${dir}/${run}.json`;
const save = () =>
  writeFile(recovery, JSON.stringify({ run, city, venue, ids, receiptPaths }), {
    mode: 0o600,
  });
await save();
const admin = createClient(config.SUPABASE_URL, config.SUPABASE_SECRET_KEY, {
  auth: { persistSession: false, autoRefreshToken: false },
});
function sql(query) {
  if (config.SUPABASE_URL !== `https://${ref}.supabase.co`)
    throw Error('target');
  return execFileSync(
    'supabase',
    ['db', 'query', '--linked', '--yes', '-o', 'json', query],
    { encoding: 'utf8', timeout: 90000, stdio: ['ignore', 'pipe', 'pipe'] },
  );
}
function check(v, label) {
  if (!v) throw Error(label);
}
async function rpc(client, name, args) {
  const r = await client.rpc(name, args);
  check(!r.error, name);
  return r.data;
}
try {
  const clients = [];
  let ownerCookie = '';
  let ownerCredentials;
  let ownerJar;
  for (let i = 0; i < 3; i++) {
    const email = `saha-booking-${run}-${i}@example.invalid`;
    const password = randomBytes(32).toString('base64url');
    const { data, error } = await admin.auth.admin.createUser({
      email,
      password,
      email_confirm: true,
      app_metadata: { saha_booking_run: run },
    });
    check(!error && data.user, 'create');
    ids.push(data.user.id);
    await save();
    const cookies = new Map();
    const client = createServerClient(
      config.SUPABASE_URL,
      config.SUPABASE_PUBLISHABLE_KEY,
      {
        cookies: {
          getAll: () => [...cookies].map(([name, value]) => ({ name, value })),
          setAll: (values) => {
            for (const c of values) cookies.set(c.name, c.value);
          },
        },
      },
    );
    const login = await client.auth.signInWithPassword({ email, password });
    check(!login.error, 'signin');
    await rpc(client, 'touch_current_session', {});
    clients.push(client);
    if (i === 0) {
      ownerCredentials = { email, password };
      ownerJar = cookies;
    }
  }
  stage = 'seed_owner';
  sql(
    `BEGIN; INSERT INTO public.cities(id,market_id,name) VALUES('${city}','IQ','Synthetic booking smoke ${run}'); INSERT INTO public.venues(id,market_id,city_id,display_name,publication_status,hourly_price_minor) VALUES('${venue}','IQ','${city}','Synthetic booking smoke ${run}','published',30000); INSERT INTO public.venue_memberships(user_id,venue_id,role,grant_reason) VALUES('${ids[0]}','${venue}','venue_admin','Synthetic booking test ${run}'); COMMIT;`,
  );
  await clients[0].auth.signOut({ scope: 'global' });
  const fresh = await clients[0].auth.signInWithPassword(ownerCredentials);
  check(!fresh.error, 'fresh_owner_session');
  await rpc(clients[0], 'touch_current_session', {});
  ownerCookie = [...ownerJar]
    .map(([name, value]) => `${name}=${value}`)
    .join('; ');
  stage = 'owner_operations';
  const date = new Date();
  date.setUTCDate(date.getUTCDate() + 2);
  date.setUTCHours(12, 0, 0, 0);
  const slot = date.toISOString();
  const weekday = new Date(date.getTime() + 3 * 3600000).getUTCDay();
  await rpc(clients[0], 'owner_set_weekly_hours', {
    p_venue: venue,
    p_weekday: weekday,
    p_opens: '00:00',
    p_closes: '23:00',
  });
  const args = {
    p_venue: venue,
    p_slot: slot,
    p_label: 'Synthetic phone reservation',
    p_note: 'Automated Development check',
    p_request_id: randomUUID(),
  };
  const booking = await rpc(clients[0], 'owner_create_manual_booking', args);
  check(
    booking === (await rpc(clients[0], 'owner_create_manual_booking', args)),
    'idempotency',
  );
  const conflict = await clients[0].rpc('owner_create_manual_booking', {
    ...args,
    p_request_id: randomUUID(),
  });
  check(Boolean(conflict.error), 'collision');
  const blockedSlot = new Date(date.getTime() + 3600000).toISOString();
  await rpc(clients[0], 'owner_block_slot', {
    p_venue: venue,
    p_slot: blockedSlot,
    p_reason: 'Synthetic closure',
  });
  const denied = await clients[1].rpc('owner_block_slot', {
    p_venue: venue,
    p_slot: blockedSlot,
    p_reason: 'Unauthorized',
  });
  check(Boolean(denied.error), 'ownership');
  const privateRead = await clients[1]
    .from('bookings')
    .select('id')
    .eq('venue_id', venue);
  check(!privateRead.error && privateRead.data.length === 0, 'private_read');
  console.log(
    'PASS: hosted manual creation, idempotency, collision, operating hours, blocking and cross-account denial',
  );

  stage = 'receipt_workflow';
  const receiptBooking = randomUUID();
  const receiptSlot = new Date(date.getTime() + 7200000).toISOString();
  sql(
    `BEGIN; INSERT INTO public.bookings(id,venue_id,customer_id,created_by,booking_kind,status,slot_start,slot_end,currency_code,amount_due_minor,payment_choice,hold_expires_at) VALUES('${receiptBooking}','${venue}','${ids[2]}','${ids[2]}','customer','hold','${receiptSlot}','${new Date(date.getTime() + 10800000).toISOString()}','IQD',15000,'deposit_50',now()+interval '15 minutes'); INSERT INTO public.booking_slot_claims(venue_id,slot_start,booking_id) VALUES('${venue}','${receiptSlot}','${receiptBooking}'); COMMIT;`,
  );
  const png = Buffer.from(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+aCI0AAAAASUVORK5CYII=',
    'base64',
  );
  let lastReceipt;
  for (let attempt = 1; attempt <= 2; attempt++) {
    const path = `${ids[2]}/${receiptBooking}/${run}-${attempt}.png`;
    receiptPaths.push(path);
    await save();
    const uploaded = await clients[2].storage
      .from('booking-receipts')
      .upload(path, png, { contentType: 'image/png', upsert: false });
    check(!uploaded.error, 'private_upload');
    lastReceipt = await rpc(clients[2], 'customer_submit_booking_receipt', {
      p_booking: receiptBooking,
      p_storage_path: path,
    });
    const own = await clients[0].storage
      .from('booking-receipts')
      .createSignedUrl(path, 60);
    check(!own.error, 'owner_private_read');
    const other = await clients[1].storage
      .from('booking-receipts')
      .createSignedUrl(path, 60);
    check(Boolean(other.error), 'cross_owner_private_denial');
    if (attempt === 1)
      await rpc(clients[0], 'owner_decide_booking_receipt', {
        p_receipt: lastReceipt,
        p_decision: 'reject',
        p_reason: 'Synthetic replacement test',
        p_verified_amount_minor: null,
      });
  }
  const decision = {
    p_receipt: lastReceipt,
    p_decision: 'verify',
    p_reason: 'Synthetic funds test; no real payment',
    p_verified_amount_minor: 15000,
  };
  await rpc(clients[0], 'owner_decide_booking_receipt', decision);
  await rpc(clients[0], 'owner_decide_booking_receipt', decision);
  const confirmed = await clients[0]
    .from('bookings')
    .select('status')
    .eq('id', receiptBooking)
    .single();
  check(confirmed.data?.status === 'confirmed', 'hosted_confirmation');
  console.log(
    'PASS: hosted private upload/read, unrelated receipt denial, rejection, replacement, and idempotent synthetic confirmation',
  );
  stage = 'owner_pages';
  const ownMemberships = await clients[0]
    .from('venue_memberships')
    .select('venue_id,venues(display_name,market_id)')
    .eq('user_id', ids[0])
    .is('revoked_at', null);
  console.log(
    JSON.stringify({
      check: 'owner_memberships',
      count: ownMemberships.data?.length ?? 0,
      errorCode: ownMemberships.error?.code ?? null,
    }),
  );
  const replay = createServerClient(
    config.SUPABASE_URL,
    config.SUPABASE_PUBLISHABLE_KEY,
    {
      cookies: {
        getAll: () => [...ownerJar].map(([name, value]) => ({ name, value })),
        setAll: () => {},
      },
    },
  );
  const replayUser = await replay.auth.getUser();
  console.log(
    JSON.stringify({
      check: 'cookie_identity',
      matches: replayUser.data.user?.id === ids[0],
    }),
  );

  for (const locale of ['en', 'tr', 'ar']) {
    const response = await fetch(
      `http://localhost:3000/${locale}/dashboard/bookings`,
      { headers: { Cookie: ownerCookie }, redirect: 'manual' },
    );
    const html = await response.text();
    console.log(
      JSON.stringify({
        check: 'owner_page',
        locale,
        http: response.status,
        bookingPresent: html.includes('Synthetic phone reservation'),
        loadError: html.includes('Booking data could not be loaded'),
        noFields: html.includes('No active fields'),
        login: html.includes('Owner sign in'),
      }),
    );
    check(
      response.status === 200 && html.includes('Synthetic phone reservation'),
      'dashboard',
    );
    console.log(
      `PASS: authenticated ${locale} booking page HTTP 200 with synthetic booking`,
    );
  }
} catch {
  failed = true;
  console.log(`FAIL: stage=${stage}; sensitive details suppressed`);
} finally {
  stage = 'cleanup';
  try {
    if (receiptPaths.length) {
      const removal = await admin.storage
        .from('booking-receipts')
        .remove(receiptPaths);
      check(!removal.error, 'object_cleanup');
    }
    sql(
      `BEGIN; DELETE FROM public.booking_payment_events WHERE booking_id IN (SELECT id FROM public.bookings WHERE venue_id='${venue}'); DELETE FROM public.booking_receipts WHERE booking_id IN (SELECT id FROM public.bookings WHERE venue_id='${venue}'); DELETE FROM public.booking_slot_claims WHERE venue_id='${venue}'; DELETE FROM public.bookings WHERE venue_id='${venue}'; DELETE FROM public.venue_slot_blocks WHERE venue_id='${venue}'; DELETE FROM public.venue_weekly_hours WHERE venue_id='${venue}'; DELETE FROM public.venue_memberships WHERE venue_id='${venue}' AND user_id='${ids[0] ?? '00000000-0000-0000-0000-000000000000'}'; UPDATE public.venues SET publication_status='suspended' WHERE id='${venue}'; COMMIT;`,
    );
    for (const id of ids) {
      const lookup = await admin.auth.admin.getUserById(id);
      check(
        lookup.data.user?.app_metadata?.saha_booking_run === run,
        'cleanup_marker',
      );
      const deleted = await admin.auth.admin.deleteUser(id);
      check(!deleted.error, 'delete');
      const verify = await admin.auth.admin.getUserById(id);
      check(
        verify.error?.status === 404 && !verify.data.user,
        'verify_deletion',
      );
    }
  } catch {
    cleanupOk = false;
    console.log(
      'BLOCKED: synthetic cleanup incomplete; recovery record retained',
    );
  }
  if (cleanupOk) {
    await unlink(recovery);
    console.log(
      'PASS: synthetic Auth users and booking rows removed; suspended synthetic field and audit evidence retained',
    );
  }
}
process.exitCode = failed || !cleanupOk ? 1 : 0;
