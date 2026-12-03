import { chromium } from '@playwright/test';
import { mkdir } from 'node:fs/promises';
import { fileURLToPath } from 'node:url';
const root = new URL('../../../docs/screenshots/final/', import.meta.url);
const ref = new URL('../../../docs/reference/owner-dashboard.html', import.meta.url);
await mkdir(root, { recursive: true });
const browser = await chromium.launch({ headless: true });
const viewports = [[390,844],[768,1024],[1440,900]];
const screens = [['home','home'],['bookings','bookings'],['payments','receipts'],['field','field'],['money','money'],['more','more']];
const languages = [['en','light'],['ar','dark'],['tr','dark']];
const errors=[];
for (const [locale,theme] of languages) for (const [width,height] of viewports) for (const [screen,refScreen] of screens) {
  if (process.env.ONLY_SCREEN && process.env.ONLY_SCREEN !== screen) continue;
  const stem = `${screen}-${locale}-${theme}-${width}x${height}`;
  const context = await browser.newContext({viewport:{width,height},colorScheme:theme,deviceScaleFactor:1});
  const page = await context.newPage();
  try {
    const response = await page.goto(`http://127.0.0.1:3000/preview/${locale}?screen=${screen}`,{waitUntil:'networkidle',timeout:45000});
    if (!response?.ok()) throw new Error(`Preview HTTP ${response?.status()}`);
    await page.evaluate(({locale,theme})=>{document.documentElement.lang=locale;document.documentElement.dir=locale==='ar'?'rtl':'ltr';document.documentElement.dataset.theme=theme;},{locale,theme});
    await page.screenshot({path:fileURLToPath(new URL(`${stem}-fixture.png`,root)),fullPage:false,animations:'disabled'});
    await page.goto(ref.href,{waitUntil:'load',timeout:45000});
    await page.evaluate(({locale,theme,refScreen})=>{window.lang(locale);window.go(refScreen);document.documentElement.dataset.theme=theme;},{locale,theme,refScreen});
    await page.screenshot({path:fileURLToPath(new URL(`${stem}-reference.png`,root)),fullPage:false,animations:'disabled'});
    console.log(stem);
  } catch(error) { errors.push(`${stem}: ${error.message}`); console.error(errors.at(-1)); }
  finally { await context.close(); }
}
await browser.close();
if (errors.length) { console.error(errors.join('\n')); process.exitCode=1; }
