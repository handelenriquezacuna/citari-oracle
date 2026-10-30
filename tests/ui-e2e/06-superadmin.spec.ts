import { test, expect } from '@playwright/test';
import { apiCall, SUPERADMIN, RUN } from './api';
import { findRowAcrossPages } from './ui';

test('06 - el superadmin suspende y reactiva un negocio', async ({ page, request }) => {
  const slug = `e2e-${RUN}`;
  const name = `Negocio E2E ${RUN}`;

  await test.step('Prepara un negocio de prueba propio (no el del dueno de los specs)', async () => {
    const types = await apiCall('GET', '/business-types');
    const r = await apiCall('POST', '/auth/register-owner', undefined, {
      businessName: name, businessTypeId: types.json[0].businessTypeId, slug,
      businessEmail: `neg.${RUN}@email.com`, ownerFirstName: 'Prueba', ownerLastName: 'E2E',
      ownerEmail: `owner.${RUN}@email.com`, password: 'Prueba1234x',
    });
    expect([200, 201], JSON.stringify(r.json)).toContain(r.status);
  });

  await test.step('El superadmin inicia sesion y ve la lista de negocios', async () => {
    await page.goto('/admin/login');
    await page.getByLabel('Correo').fill(SUPERADMIN.email);
    await page.getByLabel('Contrasena').fill(SUPERADMIN.password);
    await page.getByRole('button', { name: 'Ingresar' }).click();
    await expect(page).toHaveURL(/\/admin\/tenants/);
    await expect(page.getByRole('heading', { name: 'Negocios', level: 2 })).toBeVisible();
  });

  const row = async () => findRowAcrossPages(page, slug);
  const act = async (item: string) => {
    const r = await row();
    await r.getByRole('button', { name: 'Acciones' }).click();
    await page.getByRole('menuitem', { name: item }).click();
    await expect(page.getByRole('menu')).toHaveCount(0);
  };

  await test.step('Encuentra el negocio nuevo (ultima pagina) y lo aprueba/activa', async () => {
    await act(/Aprobar y activar|Activar/);
    await expect((await row()).getByText('Activo')).toBeVisible();
    const ok = await request.get(`/book/${slug}`);
    expect(ok.status()).toBe(200);
  });

  await test.step('Lo suspende', async () => {
    await act('Suspender');
    await expect((await row()).getByText('Suspendido')).toBeVisible();
  });

  await test.step('Su pagina publica /book/{slug} deja de estar disponible', async () => {
    const res = await page.goto(`/book/${slug}`);
    expect(res!.status()).toBe(404);
    await expect(page.getByRole('heading', { name: 'Pagina no encontrada' })).toBeVisible();
  });

  await test.step('Lo reactiva', async () => {
    await page.goto('/admin/tenants');
    await page.waitForLoadState('networkidle');
    await act('Activar');
    await expect((await row()).getByText('Activo')).toBeVisible();
  });

  await test.step('La pagina publica vuelve a estar disponible', async () => {
    const res = await page.goto(`/book/${slug}`);
    expect(res!.status()).toBe(200);
    await expect(page.getByRole('heading', { name })).toBeVisible();
  });
});
