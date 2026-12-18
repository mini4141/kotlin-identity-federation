import { defineConfig } from '@playwright/test';

// The apps answer on *.example.test names (the same names locally and on AKS). Chromium maps them to the right IP:
// HOST_RULES="MAP *.example.test 127.0.0.1" locally, one MAP per host for the cloud load balancers.
const hostRules = process.env.HOST_RULES ?? 'MAP *.example.test 127.0.0.1';

export default defineConfig({
  testDir: '.',
  timeout: 90_000,
  retries: 0,
  reporter: [['list'], ['junit', { outputFile: process.env.JUNIT_FILE ?? 'test-results/junit.xml' }]],
  use: {
    headless: true,
    viewport: { width: 1280, height: 800 },
    launchOptions: { args: [`--host-resolver-rules=${hostRules}`] },
    screenshot: 'only-on-failure',
  },
});
