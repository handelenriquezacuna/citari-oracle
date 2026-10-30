import { test, expect } from '@playwright/test';
import { ownerContext, createFutureBlock, writeState, SLUG } from './api';
import { loginOwner, pickCalendarDate } from './ui';

test('01 - el dueno configura su negocio y publica turnos', async ({ page }) => {
  const ctx = await ownerContext();

  await test.step('El dueno inicia sesion y llega al dashboard', async () => {
    await loginOwner(page);
    await expect(page.getByRole('heading', { name: 'Hola de nuevo' })).toBeVisible();
  });

  await test.step('Ve su catalogo de servicios', async () => {
    await page.getByRole('link', { name: 'Servicios' }).click();
    await expect(page).toHaveURL(/\/services/);
    await expect(page.getByRole('cell', { name: ctx.service.name })).toBeVisible();
  });

  // La pantalla de Disponibilidad genera turnos solo desde HOY hasta 30 dias (max. ~16/dia x dia
  // abierto, uno por POST): es lento, ensucia la BD y nunca llega a 2027. Por eso los turnos
  // futuros de la suite se crean por API (api.ts) y la UI se usa para VERIFICARLOS.
  const blocks = await test.step('Publica turnos futuros (por API, ver comentario)', async () => {
    const list = [];
    for (let i = 0; i < 4; i++) list.push(await createFutureBlock(ctx.token, ctx.location.locationId));
    writeState({ slug: SLUG, service: ctx.service, location: ctx.location, blocks: list });
    return list;
  });

  await test.step('Abre Disponibilidad y filtra por sede', async () => {
    await page.getByRole('link', { name: 'Disponibilidad' }).click();
    await expect(page.getByRole('heading', { name: 'Disponibilidad', level: 2 })).toBeVisible();
    await expect(page.getByRole('button', { name: /Guardar y generar turnos/ })).toBeEnabled();
    await page.getByLabel('Sede').selectOption({ label: ctx.location.name });
    // espera a que carguen los turnos de la sede (el contador existe tambien con 0)
    await expect(page.getByText(/^[1-9]\d* turno\(s\) proximos/)).toBeVisible();
  });

  await test.step('Ve listado cada turno publicado en su dia', async () => {
    for (const b of blocks) {
      await pickCalendarDate(page, b.blockDate);
      await expect(page.getByText(b.startTime.slice(0, 5), { exact: false }).first()).toBeVisible();
    }
  });
});
