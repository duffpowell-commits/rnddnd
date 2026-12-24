// Drives the web export in Chromium with an iPhone profile (viewport, touch, mobile UA). Not Safari.
const { chromium, devices } = require('playwright');
(async () => {
const url = process.argv[2];
const steps = JSON.parse(process.argv[3] || '[]');   // [["wait",ms] | ["tap",x,y] | ["shot",name]]
const browser = await chromium.launch({ args: ['--use-gl=angle', '--use-angle=swiftshader', '--enable-unsafe-swiftshader', '--ignore-gpu-blocklist'] });
const ctx = await browser.newContext({ ...devices['iPhone 14'], deviceScaleFactor: 1 });
const page = await ctx.newPage();
const errors = [];
page.on('pageerror', e => errors.push('pageerror: ' + e.message));
page.on('console', m => { if (m.type() === 'error') errors.push('console: ' + m.text().slice(0, 200)); });
await page.goto(url, { waitUntil: 'load', timeout: 60000 });
console.log('viewport', JSON.stringify(page.viewportSize()), 'ua', (await page.evaluate(() => navigator.userAgent)).slice(0, 60));
for (const s of steps) {
  if (s[0] === 'wait') await page.waitForTimeout(s[1]);
  if (s[0] === 'tap') { await page.touchscreen.tap(s[1], s[2]); await page.waitForTimeout(400); }
  if (s[0] === 'shot') { await page.screenshot({ path: s[1] + '.png' }); console.log('shot', s[1]); }
}
console.log('errors', errors.length, errors.slice(0, 6).join(' | '));
await browser.close();
})();
