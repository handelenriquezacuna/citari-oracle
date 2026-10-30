import { test, expect } from '@playwright/test';
import { readState, writeState, RUN, trackingCode } from './api';
import { reachCustomerStep, fillCustomer } from './ui';

test('02 - el cliente reserva sin crear cuenta', async ({ page }) => {
  const st = readState();
  expect(st.blocks, 'corre primero 01-dueno-configura').toBeTruthy();
  const block = st.blocks[0];

  await test.step('Llega a /book/{slug} y elige servicio, fecha y turno', async () => {
    await reachCustomerStep(page, st.slug, st.service.name, block);
  });

  await test.step('Un correo invalido muestra el mensaje de validacion', async () => {
    await fillCustomer(page, { firstName: 'Sofia', lastName: 'Campos', email: 'sofia@', phone: '8888-8888' });
    await page.getByRole('button', { name: 'Confirmar reserva' }).click();
    await expect(page.getByText('Ingresa un correo valido, por ejemplo nombre@correo.com.')).toBeVisible();
    await expect(page).toHaveURL(/\/customer/);
  });

  await test.step('Con datos validos obtiene la confirmacion con codigo CITARI-XXXXXX', async () => {
    await page.getByLabel('Correo electronico').fill(`sofia.${RUN}@email.com`);
    await page.getByRole('button', { name: 'Confirmar reserva' }).click();
    await expect(page.getByRole('heading', { name: /Listo, Sofia/ })).toBeVisible();
    const code = trackingCode(await page.locator('main, body').first().innerText());
    expect(code).toMatch(/^CITARI-[A-Z0-9]{5,8}$/);
    writeState({ code, customerEmail: `sofia.${RUN}@email.com` });
    test.info().annotations.push({ type: 'codigo', description: code! });
  });
});
