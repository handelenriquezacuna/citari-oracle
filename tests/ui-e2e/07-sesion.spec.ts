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
    // La app puede detectar el token invalido por su cuenta (revalidacion de sesion)
    // y redirigir antes del clic; con la latencia de ADB eso pasa seguido. Ambos
    // caminos son correctos: lo que se exige es terminar en /login?expired=1.
    if (!page.url().includes('expired=1')) {
      await page.getByRole('link', { name: 'Reservas' }).first().click({ timeout: 5000 }).catch(() => {});
    }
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
