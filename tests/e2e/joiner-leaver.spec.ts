import { test, expect } from '@playwright/test';

// Run by scripts/joiner-leaver.sh with EXPECT=allowed after the joiner, EXPECT=denied after the leaver.
const APP = process.env.APP_URL ?? 'http://app.example.test:8081';
const USER = process.env.E2E_USER ?? 'jdoe';
const PASSWORD = process.env.E2E_PASSWORD ?? '';
const allowed = (process.env.EXPECT ?? 'allowed') === 'allowed';
const SHOTS = process.env.SCREENSHOT_DIR;

test(`SAML login for ${USER} is ${allowed ? 'allowed' : 'denied'}`, async ({ page }) => {
  await page.goto(APP);
  await page.getByRole('link', { name: /OpenAM/ }).click();
  await page.locator('#idToken1').fill(USER);
  await page.locator('#idToken2').fill(PASSWORD);
  await page.locator('#loginButton_0').click();
  if (allowed) {
    await expect(page.locator('h1')).toContainText(`Signed in as ${USER}`, { timeout: 45_000 });
  } else {
    await page.waitForTimeout(4_000);
    await expect(page).toHaveURL(/openam\.example\.test/);
    await expect(page.locator('body')).not.toContainText('Signed in as');
  }
  if (SHOTS) await page.screenshot({ path: `${SHOTS}/jl-saml-${allowed ? 'allowed' : 'denied'}.png`, fullPage: true });
});

test(`OIDC login for ${USER} is ${allowed ? 'allowed' : 'denied'}`, async ({ page }) => {
  await page.goto(APP);
  await page.locator('#username').fill(USER);
  await page.locator('#password').fill(PASSWORD);
  await page.getByRole('button', { name: /sign in/i }).click();
  if (allowed) {
    await expect(page.locator('h1')).toContainText(`Signed in as ${USER}`, { timeout: 30_000 });
  } else {
    await expect(page).toHaveURL(/\/login\?error/);
  }
  if (SHOTS) await page.screenshot({ path: `${SHOTS}/jl-oidc-${allowed ? 'allowed' : 'denied'}.png`, fullPage: true });
});
