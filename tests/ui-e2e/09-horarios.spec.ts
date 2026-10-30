import { test, expect } from '@playwright/test';
import { API, OWNER } from './api';
import { loginOwner } from './ui';

// Regresion: el horario semanal debe guardarse, conservarse al recargar y rechazar rangos invalidos
// (apertura >= cierre, dia abierto sin horas, dia_semana fuera de 0..6, dias repetidos).
test('el horario se guarda, persiste al recargar y valida rangos', async ({ page, request }) => {
  await loginOwner(page);
  await page.goto('/availability');
  const row = page.locator('div.divide-y > div').filter({ hasText: 'Miercoles' });
  await expect(row).toBeVisible();

  // abre el miercoles con un rango que no cabe un turno de 60 min (no genera turnos)
  if (await row.getByRole('button', { name: 'Cerrado' }).count()) await row.getByRole('button', { name: 'Cerrado' }).click();
  await page.locator('#dur').selectOption('60');

  // rango invertido -> error en la UI y nada se guarda
  await row.locator('input[type=time]').nth(0).fill('18:00');
  await row.locator('input[type=time]').nth(1).fill('08:00');
  await page.getByRole('button', { name: 'Guardar y generar turnos' }).click();
  await expect(page.getByText(/apertura debe ser anterior/)).toBeVisible();

  // rango valido -> guarda y persiste
  await row.locator('input[type=time]').nth(0).fill('10:00');
  await row.locator('input[type=time]').nth(1).fill('10:30');
  await page.getByRole('button', { name: 'Guardar y generar turnos' }).click();
  await expect(page.getByText(/Horario guardado/)).toBeVisible();
  await page.reload();
  const row2 = page.locator('div.divide-y > div').filter({ hasText: 'Miercoles' });
  await expect(row2.locator('input[type=time]').nth(0)).toHaveValue('10:00');
  await expect(row2.locator('input[type=time]').nth(1)).toHaveValue('10:30');

  // la API tambien rechaza datos invalidos
  const login = await request.post(`${API}/auth/login`, { data: { email: OWNER.email, password: OWNER.password } });
  const token = (await login.json()).accessToken;
  const h = { Authorization: `Bearer ${token}` };
  const locs = await (await request.get(`${API}/locations`, { headers: h })).json();
  const locationId = locs.items[0].locationId;
  const put = (hours: unknown[]) => request.put(`${API}/business-hours`, { headers: h, data: { locationId, hours } });
  expect((await put([{ dayOfWeek: 9, isClosed: true }])).status()).toBe(422);
  expect((await put([{ dayOfWeek: 1, openTime: '18:00', closeTime: '08:00', isClosed: false }])).status()).toBe(422);
  expect((await put([{ dayOfWeek: 1, isClosed: true }, { dayOfWeek: 1, isClosed: true }])).status()).toBe(422);

  // limpieza: miercoles cerrado de nuevo
  const days = [0, 1, 2, 3, 4, 5, 6].map((d) => ({ dayOfWeek: d, isClosed: true }));
  expect((await put(days)).status()).toBe(200);
});
