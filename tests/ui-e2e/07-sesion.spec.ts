import { test, expect } from '@playwright/test';
import { loginOwner } from './ui';

test('07 - una sesion vencida redirige a /login con aviso', async ({ page }) => {
  await test.step('El dueno entra al panel', async () => {
    await loginOwner(page);
  });

  await test.step('El token vence (se corrompe en localStorage)', async () => {
    await page.evaluate(() => localStorage.setItem('citari_token', 'token.invalido.vencido'));
  });

  await test.step('Una accion del panel (ir a Reservas) redirige a /login con "Tu sesion expiro"', async () => {
    await page.getByRole('link', { name: 'Reservas' }).first().click();
    await expect(page).toHaveURL(/\/login\?expired=1/);
    await expect(page.getByText('Tu sesión expiró. Vuelve a iniciar sesión.')).toBeVisible();
    expect(await page.evaluate(() => localStorage.getItem('citari_token'))).toBeNull();
  });

  await test.step('Tambien al recargar con un token invalido', async () => {
    await page.evaluate(() => localStorage.setItem('citari_token', 'basura'));
    await page.goto('/dashboard');
    await expect(page).toHaveURL(/\/login/);
    await expect(page.getByText('Tu sesión expiró')).toBeVisible();
  });
});
