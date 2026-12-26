#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "${BASH_SOURCE[0]}")"

: "${CAPTURE_URL:?Set CAPTURE_URL}"
: "${CAPTURE_DIR:?Set CAPTURE_DIR}"
run_timed() {
  local label="$1"
  shift
  echo "[capture] $label"
  /usr/bin/time -p "$@"
}

mkdir -p "$CAPTURE_DIR"
export CAPTURE_URL CAPTURE_DIR
run_timed "capture desktop and mobile" node <<'NODE'
const fs = require('fs');
const path = require('path');
const runtime = path.join(process.env.HOME, '.local/share/omgithub-playwright');
const { createRequire } = require('module');
const requireLocal = createRequire(path.join(runtime, 'package.json'));
const { chromium } = requireLocal('playwright');

(async () => {
  let browser;
  try {
    const configPath = path.join(runtime, process.platform === 'darwin' ? 'metal.json' : 'linux.json');
    const config = JSON.parse(fs.readFileSync(configPath, 'utf8'));
    if (process.platform === 'linux') process.env.DISPLAY ||= ':' + fs.readFileSync(path.join(runtime, 'display'), 'utf8').trim();

    browser = await chromium.launch({ ...config.browser.launchOptions, timeout: 30000 });
    for (const [name, width, height] of [['desktop', 1440, 900], ['mobile', 390, 844]]) {
      const page = await browser.newPage({ viewport: { width, height } });
      page.setDefaultTimeout(30000);
      const renderingErrors = [];
      page.on('pageerror', error => renderingErrors.push(error.message));

      let response;
      try {
        response = await page.goto(process.env.CAPTURE_URL, { waitUntil: 'networkidle', timeout: 45000 });
      } catch (error) {
        const transient = /net::|Navigation timeout|Timeout|ERR_/i.test(error.message);
        throw Object.assign(error, { exitCode: transient ? 75 : 1 });
      }
      if (!response || !response.ok()) {
        const status = response ? response.status() : 0;
        throw Object.assign(new Error(`Navigation failed with HTTP ${status}`), {
          exitCode: [408, 429, 500, 502, 503, 504].includes(status) ? 75 : 1
        });
      }

      await page.locator('body').waitFor({ state: 'visible', timeout: 30000 });
      await page.waitForFunction(() => document.fonts.status === 'loaded', null, { timeout: 30000 });
      await page.waitForTimeout(1200);

      const canvas = page.locator('canvas');
      await canvas.waitFor({ state: 'visible', timeout: 30000 });
      const canvasSize = await canvas.evaluate(el => ({ width: el.width, height: el.height }));
      if (!canvasSize.width || !canvasSize.height) {
        throw Object.assign(new Error('Rendering defect: canvas has invalid dimensions'), { exitCode: 1 });
      }

      const start = page.locator('#start');
      if (await start.count() && await start.isVisible()) {
        await start.click();
        await page.waitForTimeout(700);
      }

      await page.screenshot({
        path: path.join(process.env.CAPTURE_DIR, `final-${name}.png`),
        timeout: 30000
      });
      if (renderingErrors.length) {
        throw Object.assign(new Error(`Rendering defect: ${renderingErrors.join('; ')}`), { exitCode: 1 });
      }
      await page.close();
    }
  } catch (error) {
    console.error(error.message || error);
    process.exitCode = error.exitCode || 1;
  } finally {
    if (browser) await browser.close().catch(() => {});
  }
})();
NODE
