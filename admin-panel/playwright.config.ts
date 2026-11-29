import { defineConfig, devices } from '@playwright/test';

export default defineConfig({
  testDir: './tests',
  workers: 1,
  timeout: 45_000,
  use: {
    ...devices['Desktop Chrome'],
    channel: process.env.SMARTCOUPLE_BROWSER_CHANNEL || 'chromium',
    baseURL: 'http://127.0.0.1:4178',
  },
  webServer: {
    command: 'npm run dev -- --host 127.0.0.1 --port 4178 --strictPort',
    url: 'http://127.0.0.1:4178',
    reuseExistingServer: false,
  },
});
