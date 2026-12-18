import { test, expect, Page } from '@playwright/test';

const APP = process.env.APP_URL ?? 'http://app.example.test:8081';
const USER = process.env.E2E_USER ?? 'asmith';
const PASSWORD = process.env.E2E_PASSWORD ?? '';
const SHOTS = process.env.SCREENSHOT_DIR; // set by capture-proof.sh

async function shot(page: Page, name: string) {
  if (SHOTS) await page.screenshot({ path: `${SHOTS}/${name}.png`, fullPage: true });
}

test('SAML: OpenAM login ends with OIDC claims in the sample app', async ({ page }) => {
  await page.goto(APP);
  await expect(page).toHaveURL(/hub\.example\.test.*\/login/);
  await page.getByRole('link', { name: /OpenAM/ }).click();
  await expect(page).toHaveURL(/openam\.example\.test/);
  await page.locator('#idToken1').fill(USER);
  await page.locator('#idToken2').fill(PASSWORD);
  await shot(page, '02-saml-login');
  await page.locator('#loginButton_0').click();
  await expect(page.locator('h1')).toContainText(`Signed in as ${USER}`, { timeout: 45_000 });
  await expect(page.locator('#claims')).toContainText('openam-saml');
  await expect(page.locator('#claims')).toContainText('employee_number');
  await shot(page, '01-sample-app-claims-saml');
});

test('OIDC: hub form login (bind to OpenDJ) ends with the same claims', async ({ page }) => {
  await page.goto(APP);
  await page.locator('#username').fill(USER);
  await page.locator('#password').fill(PASSWORD);
  await shot(page, '00-hub-login-page');
  await page.getByRole('button', { name: /sign in/i }).click();
  await expect(page.locator('h1')).toContainText(`Signed in as ${USER}`, { timeout: 30_000 });
  await expect(page.locator('#claims')).toContainText('opendj-ldap');
  await shot(page, '01-sample-app-claims');
});
