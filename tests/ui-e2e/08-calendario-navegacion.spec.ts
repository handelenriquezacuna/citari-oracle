import { test, expect } from '@playwright/test';

// Regresión: los botones de mes anterior/siguiente del calendario no recibían clicks de mouse
// porque el título del mes (month_caption) quedaba encima del nav. Se corrigió con `z-10` en `nav`
// (apps/frontend/components/ui/calendar.tsx). Este test asegura que no vuelva a pasar.
test('el cliente puede avanzar de mes con el mouse en la pantalla de fecha', async ({ page }) => {
  await page.goto('/book/salon-linda/datetime?service=49');
  const next = page.getByRole('button', { name: /siguiente|next/i }).first();
  await expect(next).toBeVisible();
  const before = await page.getByText(/(enero|febrero|marzo|abril|mayo|junio|julio|agosto|septiembre|octubre|noviembre|diciembre) \d{4}/i).first().textContent();
  const bb = (await next.boundingBox())!;
  await page.mouse.click(bb.x + bb.width / 2, bb.y + bb.height / 2);
  await page.waitForTimeout(500);
  const after = await page.getByText(/(enero|febrero|marzo|abril|mayo|junio|julio|agosto|septiembre|octubre|noviembre|diciembre) \d{4}/i).first().textContent();
  expect(after).not.toBe(before);
});
