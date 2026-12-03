import { createRequire } from 'node:module';
import { mkdir } from 'node:fs/promises';
import { join } from 'node:path';
import { homedir } from 'node:os';

const requireOwner = createRequire(new URL('../../../apps/owner-web/package.json', import.meta.url));
const { chromium } = requireOwner('@playwright/test');
const statePath = join(homedir(), '.saha-secrets', 'playwright', 'super-admin-development.json');
const outDir = new URL('../../../docs/screenshots/super-admin/', import.meta.url).pathname;
const reference = new URL('../../../docs/reference/SAHA%20%E2%80%93%20Administration.html', import.meta.url).href;
const origin = 'http://localhost:3001';
const referenceOnly = process.argv.includes('--reference-only');
const onlyScreen = process.argv.find((argument) => argument.startsWith('--screen='))?.slice('--screen='.length);
const screens = [
  ['home', '', 'home'],
  ['applications', '/applications', 'apps'],
  ['fields', '/venues', 'venues'],
  ['bookings', '/bookings', 'book'],
  ['owners', '/owners', 'people', 'Owners'],
  ['customers', '/people?tab=customers', 'people', 'Customers'],
  ['subscriptions', '/money?tab=subscriptions', 'money', 'Subscriptions'],
  ['payments', '/money?tab=payments', 'money', 'Payments'],
  ['cases', '/support?tab=cases', 'support', 'Disputes and refunds'],
  ['reviews', '/support?tab=reviews', 'support', 'Reviews'],
  ['notifications', '/notifications', 'notes'],
  ['analytics', '/reports?tab=analytics', 'reports', 'Analytics'],
  ['activity', '/reports?tab=activity', 'reports', 'Activity log'],
  ['cities', '/markets-cities', 'settings', 'Cities'],
  ['safety', '/security', 'settings', 'Safety'],
];
const variants = [
  ['en', 'light'], ['ar', 'dark'], ['tr', 'dark'],
];
const sizes = [[390,844],[768,1024],[1440,900]];
await mkdir(outDir, { recursive: true });
const browser = await chromium.launch({ headless: true });
let failures = 0;
try {
  for (const [locale, theme] of variants) for (const [width, height] of sizes) {
    const context = await browser.newContext({ storageState: statePath, viewport: { width, height }, colorScheme: theme });
    await context.addCookies([{ name: 'saha-theme', value: theme, url: origin }]);
    const live = await context.newPage();
    const refContext = await browser.newContext({ viewport: { width, height }, colorScheme: theme });
    const ref = await refContext.newPage();
    await ref.goto(reference, { waitUntil: 'domcontentloaded' });
    for (const [name, route, refPage, refTab] of screens.filter(([name]) => !onlyScreen || name === onlyScreen)) {
      const stem = `${name}-${locale}-${theme}-${width}x${height}`;
      try {
        if (!referenceOnly) {
          await live.goto(`${origin}/${locale}/admin${route}`, { waitUntil: 'domcontentloaded', timeout: 30000 });
          await live.locator('h1').first().waitFor({ timeout: 30000 });
          if (new URL(live.url()).pathname.includes('/login')) throw new Error('session redirected to login');
          const errors = await live.getByText(/could not be loaded|failed to load|internal server error/i).allTextContents();
          if (errors.length) throw new Error(errors.join('; '));
          await live.waitForTimeout(550);
          await live.screenshot({ path: join(outDir, `${stem}-live.jpg`), type: 'jpeg', quality: 82 });
        }
        await ref.evaluate(({page, tab, theme}) => {
          document.documentElement.dataset.theme = theme;
          if (page === 'people') S.t.people = tab;
          if (page === 'money') S.t.money = tab;
          if (page === 'support') S.t.support = tab;
          if (page === 'reports') S.t.reports = tab;
          if (page === 'settings') S.t.settings = tab;
          go(page);
        }, { page: refPage, tab: refTab, theme });
        await ref.waitForTimeout(550);
        await ref.screenshot({ path: join(outDir, `${stem}-reference.jpg`), type: 'jpeg', quality: 82 });
        console.log(`PASS ${stem}`);
      } catch (error) {
        failures++;
        console.log(`FAIL ${stem}: ${error.message}`);
      }
    }
    await context.close();
    await refContext.close();
  }
} finally {
  await browser.close();
}
console.log(`Capture complete: ${screens.filter(([name]) => !onlyScreen || name === onlyScreen).length * variants.length * sizes.length - failures} pairs, ${failures} failures`);
if (failures) process.exitCode = 1;
