import { expect, test, type Page } from '@playwright/test';
import { mkdir } from 'node:fs/promises';
import path from 'node:path';

// Use a dedicated local test owner; this test submits a real application.
const email = process.env.OWNER_E2E_EMAIL;
const password = process.env.OWNER_E2E_PASSWORD;
const city = process.env.OWNER_E2E_CITY ?? 'Baghdad';
const fieldName = `Playwright Field ${new Date().toISOString().slice(0, 16)}`;
const screenshotDir = path.resolve(process.cwd(), '../../docs/design-screenshots/owner-onboarding');

async function captureBothThemes(page: Page, step: string) {
  for (const theme of ['light', 'dark'] as const) {
    const toggle = page.locator('.onb-theme-toggle');
    const isDark = (await toggle.getAttribute('aria-pressed')) === 'true';
    if (isDark !== (theme === 'dark')) await toggle.click();
    await page.waitForTimeout(150);
    await page.screenshot({ path: path.join(screenshotDir, `${step}-${theme}.png`), fullPage: true });
  }
}

test('owner validates, resumes, completes all ten steps, and submits for review', async ({ page }) => {
  test.skip(!email || !password, 'Set OWNER_E2E_EMAIL and OWNER_E2E_PASSWORD to a dedicated, disposable local owner account.');
  await mkdir(screenshotDir, { recursive: true });

  await page.goto('/en/login');
  await page.getByLabel('Email address').fill(email!);
  await page.getByLabel('Password').fill(password!);
  await page.getByRole('button', { name: 'Sign in securely' }).click();
  await page.waitForURL('**/en/onboarding**');

  await expect(page.getByRole('heading', { name: 'First, what should we call you?' })).toBeVisible();
  await captureBothThemes(page, 'step-01-name');
  await page.getByRole('button', { name: 'Continue' }).click();
  await expect(page.getByRole('alert')).toContainText('Complete this step');
  await page.getByLabel('Full name').fill('SAHA Test Owner');
  await page.getByRole('button', { name: 'Continue' }).click();
  await expect(page).toHaveURL(/step=market/);
  await page.reload();
  await expect(page.getByRole('heading', { name: 'Where is your field?' })).toBeVisible();
  await captureBothThemes(page, 'step-02-market');

  await page.getByRole('button', { name: /Iraq/ }).click();
  await expect(page).toHaveURL(/step=phone/);
  await expect(page.getByText('+964')).toBeVisible();
  await page.getByLabel('Phone number').fill('7701234567');
  await page.getByRole('button', { name: 'Continue' }).click();
  await expect(page).toHaveURL(/step=city/);
  await page.getByRole('button', { name: city }).click();
  await expect(page).toHaveURL(/step=field-name/);
  await page.getByLabel('Field name').fill(fieldName);
  await page.getByRole('button', { name: 'Continue' }).click();
  await expect(page).toHaveURL(/step=location/);
  await expect(page.locator('.onb-map')).toBeVisible();
  await expect(page.locator('.maplibregl-canvas')).toBeVisible();
  await page.locator('.onb-map').click({ position: { x: 200, y: 150 } });
  await expect(page.locator('.onb-coordinate-saved')).toBeAttached({ timeout: 20000 });
  await captureBothThemes(page, 'step-06-location');

  await page.getByRole('button', { name: 'Continue' }).click();
  await expect(page).toHaveURL(/step=address/);
  const address = page.getByLabel('Street address');
  if (!(await address.inputValue())) await address.fill(`Test street, ${city}`);
  await page.getByRole('button', { name: 'Continue' }).click();
  await expect(page).toHaveURL(/step=price-hours/);
  await page.getByLabel('Hourly price').fill('25000');
  await page.getByRole('button', { name: 'Continue' }).click();
  await expect(page).toHaveURL(/step=photos-facilities/);
  await page.getByRole('button', { name: 'Continue' }).click();
  await expect(page).toHaveURL(/step=review/);
  await expect(page.getByRole('heading', { name: 'Ready to submit?' })).toBeVisible();
  await captureBothThemes(page, 'step-10-review');

  await page.getByRole('button', { name: 'Submit for review' }).click();
  await page.waitForURL('**/en/onboarding/status');
  await expect(page.getByRole('heading', { name: 'Your application is in review' })).toBeVisible();
  await captureBothThemes(page, 'status');
});
