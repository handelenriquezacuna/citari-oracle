import { test, expect } from '@playwright/test';
import { readState } from './api';
import { pickCalendarDate } from './ui';

test('03 - el cliente consulta, reagenda y cancela con su codigo', async ({ page }) => {
  const st = readState();
  expect(st.code, 'corre primero 02-cliente-reserva').toBeTruthy();
  const [orig, other] = st.blocks;

  await test.step('Consulta /track/{codigo}: estado en espanol, fecha y sede', async () => {
    await page.goto(`/track/${st.code}`);
    await expect(page.getByRole('heading', { name: 'Detalle de tu cita' })).toBeVisible();
    await expect(page.getByText('Pendiente', { exact: true })).toBeVisible();
    await expect(page.getByText(/2027/)).toBeVisible();
    await expect(page.getByText(st.location.name)).toBeVisible();
    await expect(page.getByText(orig.startTime.slice(0, 5))).toBeVisible();
  });

  await test.step('Reagenda a otro turno real', async () => {
    await page.getByRole('link', { name: 'Reagendar' }).click();
    await expect(page.getByRole('heading', { name: 'Elige un nuevo horario' })).toBeVisible();
    await pickCalendarDate(page, other.blockDate);
    await page.getByRole('button', { name: other.startTime.slice(0, 5), exact: true }).click();
    await page.getByRole('button', { name: 'Confirmar nuevo horario' }).click();
    await expect(page.getByText('Nuevo horario confirmado')).toBeVisible();
  });

  await test.step('El estado cambia a Reagendada y muestra el nuevo turno', async () => {
    await page.getByRole('link', { name: 'Ver detalle' }).click();
    await expect(page.getByText('Reagendada', { exact: true })).toBeVisible();
    await expect(page.getByText(other.startTime.slice(0, 5))).toBeVisible();
  });

  await test.step('Cancela con confirmacion', async () => {
    await page.getByRole('link', { name: 'Cancelar' }).click();
    page.once('dialog', (d) => {
      expect(d.message()).toContain('cancelar');
      d.accept();
    });
    await page.getByRole('button', { name: 'Confirmar cancelacion' }).click();
    await expect(page.getByText('Cita cancelada')).toBeVisible();
  });

  await test.step('Reagendar/Cancelar desaparecen y el estado es Cancelada', async () => {
    await page.goto(`/track/${st.code}`);
    await expect(page.getByText('Cancelada', { exact: true })).toBeVisible();
    await expect(page.getByRole('link', { name: 'Reagendar' })).toHaveCount(0);
    await expect(page.getByRole('link', { name: 'Cancelar' })).toHaveCount(0);
    await expect(page.getByText('Esta reserva ya no admite cambios.')).toBeVisible();
  });
});
