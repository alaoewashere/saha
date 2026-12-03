import { createRequire } from 'node:module';
import { mkdir, chmod } from 'node:fs/promises';
import { join } from 'node:path';
import { homedir } from 'node:os';

const requireOwner = createRequire(new URL('../../../apps/owner-web/package.json', import.meta.url));
const { chromium } = requireOwner('@playwright/test');
const email = process.env.SAHA_E2E_ADMIN_EMAIL;
const password = process.env.SAHA_E2E_ADMIN_PASSWORD;
const code = process.env.SAHA_E2E_ADMIN_ACCESS_CODE;
if (!email || !password || !code) throw new Error('Missing SAHA_E2E_ADMIN credentials in local environment');

const origin = 'http://localhost:3001';
const stateDir = join(homedir(), '.saha-secrets', 'playwright');
const statePath = join(stateDir, 'super-admin-development.json');
await mkdir(stateDir, { recursive: true, mode: 0o700 });
await chmod(stateDir, 0o700);

const browser = await chromium.launch({ headless: true });
try {
  const context = await browser.newContext({ viewport: { width: 1440, height: 900 } });
  const page = await context.newPage();
  await page.goto(`${origin}/en/admin/login`, { waitUntil: 'domcontentloaded' });
  await page.locator('form.auth-form[data-hydrated="true"]').waitFor({ timeout: 20000 });
  await page.locator('#admin-email').fill(email);
  await page.locator('#admin-password').fill(password);
  await page.locator('form button[type="submit"]').click();
  await page.waitForTimeout(1000);
  if (await page.locator('#admin-access-code').count() === 0) {
    const message = await page.locator('[role="alert"]').allTextContents();
    throw new Error(`Password step did not advance: ${message.join(' | ') || 'no visible error'}`);
  }
  await page.locator('#admin-access-code').waitFor({ state: 'visible', timeout: 20000 });
  await page.locator('form.auth-form[data-hydrated="true"]').waitFor({ timeout: 20000 });
  await page.locator('#admin-access-code').fill(code);
  await page.locator('form button[type="submit"]').click();
  await page.waitForURL(`${origin}/en/admin`, { timeout: 20000 });
  await page.getByRole('heading', { name: /admin/i, level: 1 }).waitFor();
  await context.storageState({ path: statePath });
  await chmod(statePath, 0o600);
  console.log(`Development Super Admin session saved outside repository: ${statePath}`);
  for (const route of ['', '/bookings', '/people?tab=customers', '/money', '/support', '/notifications', '/reports', '/reports?tab=activity']) {
    await page.goto(`${origin}/en/admin${route}`, { waitUntil: 'domcontentloaded' });
    const title = await page.locator('h1').first().textContent();
    const error = await page.getByText(/could not be loaded|could not be saved|unavailable/i).allTextContents();
    console.log(`${route || '/'}: ${title?.trim() ?? '(no title)'}${error.length ? ` ERROR ${error.join('; ')}` : ' OK'}`);
  }
  await context.close();
} finally {
  await browser.close();
}
