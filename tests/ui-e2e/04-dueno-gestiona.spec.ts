import { test, expect } from '@playwright/test';
import { readState, apiCall, login, RUN } from './api';
import { loginOwner, findRowAcrossPages, clickUntilPage } from './ui';

test('04 - el dueno gestiona reservas y pagina listas', async ({ page }) => {
  const st = readState();
  expect(st.code, 'corre primero 02/03').toBeTruthy();
  const token = await login();
  let code2 = '';

  await test.step('Llega una segunda reserva (por API, porque la primera fue cancelada en 03)', async () => {
    const b = st.blocks[2];
    const r = await apiCall('POST', `/public/${st.slug}/bookings`, undefined, {
      serviceId: st.service.serviceId, locationId: st.location.locationId, availabilityBlockId: b.availabilityBlockId,
      customer: { firstName: 'Mario', lastName: 'Vargas', email: `mario.${RUN}@email.com`, phone: '8777-7777' },
    });
    expect(r.status).toBe(201);
    code2 = r.json.trackingCode;
  });

  await loginOwner(page);

  await test.step('Ve en Reservas la cancelada de 03 y la nueva pendiente', async () => {
    await page.getByRole('link', { name: 'Reservas' }).first().click();
    await expect(page.getByRole('heading', { name: 'Reservas', level: 2 })).toBeVisible();
    const cancelled = await findRowAcrossPages(page, st.code);
    await expect(cancelled.getByText('Cancelada')).toBeVisible();
    await page.getByRole('link', { name: 'Reservas' }).first().click();
    const row = await findRowAcrossPages(page, code2);
    await expect(row.getByText('Pendiente')).toBeVisible();
  });

  await test.step('Confirma la reserva nueva', async () => {
    const row = await findRowAcrossPages(page, code2);
    await row.getByRole('button', { name: 'Acciones' }).click();
    await page.getByRole('menuitem', { name: 'Confirmar' }).click();
    await expect(row.getByText('Confirmada')).toBeVisible();
  });

  await test.step('La completa', async () => {
    const row = await findRowAcrossPages(page, code2);
    await row.getByRole('button', { name: 'Acciones' }).click();
    await page.getByRole('menuitem', { name: 'Completar' }).click();
    await expect(row.getByText('Completada')).toBeVisible();
  });

  await test.step('La paginacion funciona en Clientes', async () => {
    // Si el tenant tiene <= 20 clientes se siembran por API para que haya 2 paginas.
    const list = await apiCall('GET', '/customers?pageSize=1', token);
    for (let i = list.json.total; i < 22; i++) {
      await apiCall('POST', '/customers', token, { firstName: `Pag${i}`, lastName: 'E2E', email: `pag${i}.${RUN}@email.com`, phone: '8000-0000' });
    }
    await page.getByRole('link', { name: 'Clientes' }).click();
    await expect(page.getByText(/Pagina 1 de \d+/)).toBeVisible();
    await expect(page.getByRole('button', { name: 'Anterior' })).toBeDisabled();
    // En `next dev` React StrictMode lanza dos GET iguales al montar; un click antes de que
    // terminen se pierde. Se espera a que la red quede quieta (limitacion de la prueba, no del producto).
    await page.waitForLoadState('networkidle');
    const firstPageFirstRow = await page.getByRole('row').nth(1).innerText();
    await clickUntilPage(page, 'Siguiente', 2);
    await expect(page.getByText(/Pagina 2 de \d+/)).toBeVisible();
    // El indicador de pagina cambia antes que las filas (llegan con la latencia de la API):
    // aserto con reintento en vez de leer una sola vez.
    await expect(page.getByRole('row').nth(1)).not.toHaveText(firstPageFirstRow);
    await clickUntilPage(page, 'Anterior', 1);
    await expect(page.getByText(/Pagina 1 de \d+/)).toBeVisible();
  });
});
