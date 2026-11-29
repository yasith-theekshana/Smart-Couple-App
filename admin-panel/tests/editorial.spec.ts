import { expect, test, type Page } from '@playwright/test';

const supabaseUrl = new URL(process.env.VITE_SUPABASE_URL ?? 'http://127.0.0.1:0');
if (!['localhost', '127.0.0.1'].includes(supabaseUrl.hostname)) {
  throw new Error('Editorial UI tests require disposable local Supabase');
}

async function login(page: Page, role: 'ADMIN' | 'READER') {
  const email = process.env[`SMARTCOUPLE_TEST_${role}_EMAIL`];
  const password = process.env[`SMARTCOUPLE_TEST_${role}_PASSWORD`];
  if (!email || !password) throw new Error('Local fixture account is missing');
  await page.goto('/');
  await page.getByLabel('Email').fill(email);
  await page.getByLabel('Password').fill(password);
  await page.getByRole('button', { name: 'Sign in', exact: true }).click();
}

test('a confirmed reader cannot open editorial tools', async ({ page }) => {
  await login(page, 'READER');
  await expect(page.getByRole('heading', { name: 'Administrator access required' })).toBeVisible();
  await page.getByRole('button', { name: 'Sign out' }).click();
  await expect(page.getByRole('heading', { name: 'Editorial sign-in' })).toBeVisible();
});

test('a verified editor can preview, publish, unpublish, and delete', async ({ page }) => {
  await login(page, 'ADMIN');
  await expect(page.getByRole('heading', { name: 'Relationship articles' })).toBeVisible();
  await page.reload();
  await expect(page.getByRole('heading', { name: 'Relationship articles' })).toBeVisible();
  await page.getByRole('button', { name: 'Create article' }).click();
  const fixture = 'Editorial test ' + Date.now();
  await page.getByLabel('French title').fill(fixture);
  await page.getByLabel('French summary').fill('Résumé pour la vérification.');
  await page.getByLabel('French content').fill('# En-tête de test\n\nContenu de vérification.');
  await page.getByLabel('Category').fill('Vérification');
  await page.getByLabel('Preview').selectOption('en');
  await expect(page.getByRole('heading', { name: 'En-tête de test' })).toBeVisible();
  await page.getByRole('button', { name: 'Save draft' }).click();
  const item = page.getByRole('listitem').filter({ hasText: fixture });
  await expect(item).toContainText('draft');
  await item.getByRole('button', { name: 'Edit' }).click();
  await page.getByRole('button', { name: 'Publish' }).click();
  await expect(item).toContainText('published');
  await item.getByRole('button', { name: 'Edit' }).click();
  await page.getByRole('button', { name: 'Unpublish' }).click();
  await expect(item).toContainText('draft');
  await item.getByRole('button', { name: 'Edit' }).click();
  page.once('dialog', (dialog) => void dialog.accept());
  await page.getByRole('button', { name: 'Delete', exact: true }).click();
  await expect(item).toHaveCount(0);
});
