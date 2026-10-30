import { test, expect, Browser } from '@playwright/test';
import { ownerContext, createFutureBlock, apiCall, SLUG, RUN } from './api';
import { reachCustomerStep, fillCustomer } from './ui';

/**
 * Prueba de locks: dos clientes (contextos de navegador independientes) llegan al paso final
 * del MISMO turno y pulsan "Confirmar reserva" a la vez. La BD debe serializar con el lock de
 * fila del turno: exactamente 1 reserva (codigo) y 1 mensaje de error legible.
 */
test('05a - dos clientes reservan el mismo turno a la vez (x3 rondas)', async ({ browser }) => {
  test.setTimeout(240_000);
  const { token, service, location } = await ownerContext();

  for (let round = 1; round <= 3; round++) {
    await test.step(`Ronda ${round}: un turno nuevo, dos clientes, click simultaneo`, async () => {
      const block = await createFutureBlock(token, location.locationId);
      const names = ['A', 'B'];
      const ctxs = await Promise.all(names.map(() => browser.newContext({ locale: 'es-CR' })));
      const pages = await Promise.all(ctxs.map((c) => c.newPage()));

      await Promise.all(
        pages.map(async (p, i) => {
          await reachCustomerStep(p, SLUG, service.name, block);
          await fillCustomer(p, { firstName: `Cliente${names[i]}`, lastName: `Ronda${round}`, email: `cli${names[i]}.r${round}.${RUN}@email.com`, phone: `8${round}00-000${i}` });
        })
      );

      const btns = pages.map((p) => p.getByRole('button', { name: 'Confirmar reserva' }));
      await Promise.all(btns.map((b) => b.click()));

      // Espera a que cada pagina muestre un desenlace: confirmacion o error.
      const outcomes = await Promise.all(
        pages.map(async (p, i) => {
          const ok = p.getByText('Reserva registrada');
          const err = p.locator('p.text-destructive').filter({ hasText: /\S{3,}/ });
          await expect(ok.or(err).first()).toBeVisible({ timeout: 30_000 });
          if (await ok.isVisible()) {
            const code = (await p.locator('p.font-mono').first().innerText()).trim();
            return { who: names[i], won: true, text: code };
          }
          // Los mensajes de validacion de campo tambien son p.text-destructive; el de error
          // de la API es el ultimo (fuera de los campos) y debe estar en pantalla.
          const msg = (await err.last().innerText()).trim();
          return { who: names[i], won: false, text: msg };
        })
      );

      const winners = outcomes.filter((o) => o.won);
      const losers = outcomes.filter((o) => !o.won);
      test.info().annotations.push({
        type: `ronda ${round}`,
        description: `GANO ${winners.map((w) => `cliente ${w.who} (${w.text})`).join(',') || 'nadie'} | PERDIO ${losers.map((l) => `cliente ${l.who}: "${l.text}"`).join(',') || 'nadie'}`,
      });
      await pages[outcomes.findIndex((o) => !o.won) >= 0 ? outcomes.findIndex((o) => !o.won) : 0].screenshot({
        path: `test-results/05a-ronda${round}-perdedor.png`,
      });

      expect(winners, 'exactamente un ganador').toHaveLength(1);
      expect(winners[0].text).toMatch(/^CITARI-[A-Z0-9]{5,8}$/);
      expect(losers, 'exactamente un perdedor').toHaveLength(1);
      expect(losers[0].text.length).toBeGreaterThan(5);
      expect(losers[0].text, 'sin errores crudos de Oracle').not.toMatch(/ORA-\d+/i);
      await Promise.all(ctxs.map((c) => c.close()));
    });
  }
});

test('05b - API: 10 POST en paralelo sobre el mismo turno -> 1x201 y 9x409', async () => {
  const { token, service, location } = await ownerContext();
  const block = await createFutureBlock(token, location.locationId);
  const results = await Promise.all(
    Array.from({ length: 10 }, (_, i) =>
      apiCall('POST', `/public/${SLUG}/bookings`, undefined, {
        serviceId: service.serviceId,
        locationId: location.locationId,
        availabilityBlockId: block.availabilityBlockId,
        customer: { firstName: `Par${i}`, lastName: 'Carrera', email: `par${i}.${RUN}@email.com`, phone: `7000-00${String(i).padStart(2, '0')}` },
      })
    )
  );
  const count = (s: number) => results.filter((r) => r.status === s).length;
  const detail409 = results.find((r) => r.status === 409)?.json?.detail;
  test.info().annotations.push({
    type: 'API 10 paralelos',
    description: `201 x${count(201)}, 409 x${count(409)}, otros: ${results.filter((r) => ![201, 409].includes(r.status)).map((r) => r.status).join(',') || 'ninguno'}; detalle 409: "${detail409}"`,
  });
  expect(count(201)).toBe(1);
  expect(count(409)).toBe(9);
  expect(JSON.stringify(results.map((r) => r.json))).not.toMatch(/ORA-\d+/);
});
