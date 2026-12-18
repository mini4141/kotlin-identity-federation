import { test, expect } from '@playwright/test';

// Screenshots for proof/ (run by scripts/capture-proof.sh). Each test saves one or two PNGs to SCREENSHOT_DIR.
const SHOTS = process.env.SCREENSHOT_DIR ?? 'test-results';
const PREFIX = process.env.SHOT_PREFIX ?? '';
const GRAFANA = process.env.GRAFANA_URL ?? 'http://127.0.0.1:3300';
const PROM = process.env.PROM_URL ?? 'http://127.0.0.1:9090';
const AM = 'http://openam.example.test:8080/openam';

test('OpenAM console: realm, Groovy auth script and SAML entities', async ({ page }) => {
  test.skip(!process.env.AM_ADMIN_PASSWORD, 'no admin password');
  await page.goto(`${AM}/XUI/?service=adminconsoleservice#login/`);
  await page.locator('#idToken1').fill('amadmin');
  await page.locator('#idToken2').fill(process.env.AM_ADMIN_PASSWORD!);
  await page.locator('#loginButton_0').click();
  await page.waitForURL(/realms|console/, { timeout: 30_000 });
  await page.goto(`${AM}/XUI/?service=adminconsoleservice#realms/%2F/scripts/edit/${process.env.AM_SCRIPT_ID}`);
  await expect(page.locator('body')).toContainText('hr-only', { timeout: 20_000 });
  await page.waitForTimeout(1500);
  await page.screenshot({ path: `${SHOTS}/${PREFIX}03-openam-console.png`, fullPage: true });
  await page.goto(`${AM}/XUI/?service=adminconsoleservice#realms/%2F/applications-federation-entity-providers`);
  await page.waitForTimeout(3000);
  await page.screenshot({ path: `${SHOTS}/${PREFIX}03b-openam-saml-entities.png`, fullPage: true });
});

test('Grafana: logins per protocol and SCIM latency', async ({ page }) => {
  await page.setViewportSize({ width: 1600, height: 1100 });
  await page.goto(`${GRAFANA}/d/identity-hub/identity-hub?orgId=1&from=now-30m&to=now&theme=light`);
  await expect(page.getByText('Successful logins by protocol')).toBeVisible({ timeout: 30_000 });
  await page.waitForTimeout(8000);
  await page.screenshot({ path: `${SHOTS}/${process.env.GRAFANA_SHOT ?? '04-grafana-logins'}.png`, fullPage: true });
});

test('Prometheus: brute-force alert firing', async ({ page }) => {
  test.skip(!!process.env.SKIP_ALERT, 'alert not part of this run');
  await page.goto(`${PROM}/alerts?state=firing`);
  await expect(page.locator('body')).toContainText('BruteForceLoginFailures', { timeout: 20_000 });
  const toggle = page.getByText('BruteForceLoginFailures').first();
  await toggle.click().catch(() => {});
  await page.waitForTimeout(1500);
  await page.screenshot({ path: `${SHOTS}/${PREFIX}05-failed-login-alert.png`, fullPage: true });
});
