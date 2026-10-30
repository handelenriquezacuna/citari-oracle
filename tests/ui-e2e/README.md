# Suite E2E de navegador (Playwright)

Recorre los journeys reales de Citari en Chromium contra el stack ya levantado:
frontend `http://localhost:3000`, API `http://localhost:8000` (Oracle Autonomous Database, esquema `CITARI_DEV`).
Los tests ensucian la BD con datos de prueba (turnos en 2027 con fecha/minuto aleatorios, clientes y negocios `e2e-*`), por lo que se pueden repetir.

## Instalar y correr

```bash
cd tests/ui-e2e
npm install
npx playwright install chromium
npx playwright test            # todos los specs, en orden, 1 worker
npx playwright show-report     # reporte HTML (playwright-report/)
```

Variables opcionales: `API_URL` (default `http://localhost:8000/api/v1`), `TENANT_SLUG` (default `salon-linda`), `OWNER_EMAIL` (default `adriana.ramirez@email.com`, clave `bowner123`). Superadmin: `handel.enriquez@citari.admin` / `Admin123`.

Los specs 01 a 04 comparten estado (`.state.json`: turnos y codigo de reserva) y deben correr en orden, que es el orden alfabetico por defecto.

## Que cubre cada spec

| Spec | Journey |
|---|---|
| 01-dueno-configura | Login del dueno, dashboard, servicios, Disponibilidad filtrando por sede y turnos futuros listados. Los turnos se crean por API (la UI solo genera desde hoy hasta 30 dias, uno por POST) y se verifican en la UI. |
| 02-cliente-reserva | `/book/{slug}`: servicio, fecha y turno, correo invalido (mensaje de validacion), datos validos y codigo `CITARI-XXXXXX`. |
| 03-cliente-tracking | `/track/{codigo}`: estado en espanol, fecha y sede; reagendar a otro turno; cancelar con `confirm`; desaparecen Reagendar/Cancelar. |
| 04-dueno-gestiona | El dueno ve las reservas, confirma y completa una nueva, y la paginacion de Clientes funciona (siembra clientes si hacen falta). |
| 05-concurrencia | 05a: dos contextos de navegador pulsan "Confirmar reserva" a la vez sobre el mismo turno (x3 rondas); 1 codigo y 1 mensaje legible, sin `ORA-`. 05b: 10 POST paralelos al API, 1x201 y 9x409. El ganador y el mensaje del perdedor quedan en las annotations del reporte. |
| 06-superadmin | Login superadmin, lista de negocios, crea un negocio de prueba, lo activa, suspende (su `/book/{slug}` da 404), reactiva (vuelve a 200). |
| 07-sesion | Token invalido en `localStorage`: ir a Reservas redirige a `/login?expired=1` con "Tu sesion expiro"; igual al recargar. |
| 08-calendario-navegacion | Falla conocida del producto, marcada `test.fail()`: pasa mientras el bug exista y avisa cuando se arregle. |

## Ultima corrida (9 tests, 9 pasaron, 55.7 s)

| spec | pasos | resultado | duracion |
|---|---|---|---|
| 01-dueno-configura | 5 | OK | 6.2 s |
| 02-cliente-reserva | 3 | OK | 3.6 s |
| 03-cliente-tracking | 5 | OK | 4.9 s |
| 04-dueno-gestiona | 5 | OK | 6.9 s |
| 05a concurrencia UI (3 rondas) | 3 | OK: 1 ganador y 1 perdedor por ronda | 13.3 s |
| 05b concurrencia API | 1 | OK: 1x201 y 9x409 | 1.9 s |
| 06-superadmin | 6 | OK | 11.4 s |
| 07-sesion | 4 | OK | 5.0 s |
| 08-calendario-navegacion | 1 | falla esperada (bug del producto) | 1.9 s |

Concurrencia: mensaje del perdedor `"El bloque de disponibilidad ya esta ocupado."` (sin `ORA-`); en la API el 409 trae el mismo detalle.

## Fallas del producto

1. **Calendario: los botones de mes anterior/siguiente no reciben clicks de mouse.** El div del titulo (`month_caption`, `relative`) tapa el `nav` (`absolute`); `elementFromPoint` en el centro del boton devuelve el titulo y el click no cambia el mes. Archivo: `apps/frontend/components/ui/calendar.tsx:21-25`. Arreglo probable: `z-10` en `nav` o `pointer-events-none` en `month_caption`. Impacto: el cliente solo ve el primer mes con cupo en `/book/{slug}/datetime`, en `/track/{code}/reschedule` y en Disponibilidad del dueno. Los specs navegan con teclado (foco + Enter); 08 lo documenta. Captura en el reporte HTML.

## Limitaciones de la prueba (no del producto)

- Sin `data-testid`; todo se ubica por rol, texto o label. Sugeridos si se quiere endurecer: boton de mes del calendario en `components/ui/calendar.tsx`, filas de `BookingsManager.tsx` (~l.145) y `TenantsManager.tsx` (~l.170) con `data-testid="booking-row-{trackingCode}"` / `tenant-row-{slug}`.
- Las listas paginan de 20 en 20 sin buscador del lado del servidor, asi que la fila se busca recorriendo paginas (`findRowAcrossPages` en `ui.ts`).
- Bajo `next dev`, React StrictMode lanza dos GET al montar una lista y un click temprano en "Siguiente" puede perderse; la prueba reintenta (`clickUntilPage`).
- El menu Radix abierto marca el resto de la pagina `aria-hidden`; se espera a que cierre antes de consultar filas.
- Los turnos deben durar >= la duracion del servicio (50 min): el API publico oculta los mas cortos; la suite crea turnos de 60 min.
