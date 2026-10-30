import { expect, Page } from '@playwright/test';
import { Block, OWNER } from './api';

export async function loginOwner(page: Page) {
  await page.goto('/login');
  await page.getByLabel('Correo electronico').fill(OWNER.email);
  await page.getByLabel('Contrasena').fill(OWNER.password);
  await page.getByRole('button', { name: 'Entrar al panel' }).click();
  await expect(page).toHaveURL(/\/dashboard/);
}

const MESES = ['enero','febrero','marzo','abril','mayo','junio','julio','agosto','septiembre','octubre','noviembre','diciembre'];

/** Navega el calendario (react-day-picker) hasta el mes de la fecha y hace click en el dia. */
export async function pickCalendarDate(page: Page, isoDate: string) {
  const [y, m, d] = isoDate.split('-').map(Number);
  const captionRe = new RegExp(`^(${MESES.join('|')})\\s+\\d{4}$`, 'i');
  const caption = page.locator('span, div').filter({ hasText: captionRe }).last();
  for (let i = 0; i < 40; i++) {
    const [cm, cy] = ((await caption.textContent()) ?? '').trim().toLowerCase().split(/\s+/);
    const diff = (y - Number(cy)) * 12 + (m - 1 - MESES.indexOf(cm));
    if (diff === 0) break;
    // PRODUCTO: el click de mouse no llega a los botones de mes (los tapa el div del titulo,
    // apps/frontend/components/ui/calendar.tsx:21-25 nav absolute vs month_caption relative).
    // Se navega como un usuario de teclado: foco + Enter. Ver 08-calendario-navegacion.spec.ts.
    const btn = page.getByRole('button', { name: diff > 0 ? /siguiente|next/i : /anterior|previous/i }).first();
    await btn.focus();
    await btn.press('Enter');
    await expect(caption).not.toHaveText(`${cm} ${cy}`, { ignoreCase: true });
  }
  // aria-label del dia: "domingo, 25 de julio de 2027" (el mismo numero tambien aparece como dia "outside")
  await page.locator(`button[aria-label$=" ${d} de ${MESES[m - 1]} de ${y}"]`).first().click();
}

export async function pickSlot(page: Page, b: Pick<Block, 'blockDate' | 'startTime'>) {
  await pickCalendarDate(page, b.blockDate);
  await page.getByRole('button', { name: b.startTime.slice(0, 5), exact: true }).click();
}

/** Flujo publico hasta la pantalla de datos del cliente para un turno concreto. */
export async function reachCustomerStep(page: Page, slug: string, serviceName: string, block: Block) {
  await page.goto(`/book/${slug}`);
  await page.getByRole('link', { name: 'Empezar reserva' }).click();
  await page.getByRole('button', { name: new RegExp(serviceName) }).click();
  await page.getByRole('link', { name: 'Continuar' }).click();
  await expect(page.getByRole('heading', { name: 'Escoge fecha y hora' })).toBeVisible();
  await pickSlot(page, block);
  await page.getByRole('link', { name: 'Continuar' }).click();
  await expect(page.getByRole('heading', { name: 'Completa tus datos' })).toBeVisible();
}

export async function fillCustomer(page: Page, c: { firstName: string; lastName: string; email: string; phone: string }) {
  await page.getByLabel('Nombre', { exact: true }).fill(c.firstName);
  await page.getByLabel('Apellido', { exact: true }).fill(c.lastName);
  await page.getByLabel('Correo electronico').fill(c.email);
  await page.getByLabel('Telefono').fill(c.phone);
}

const pageLabel = (page: Page) => page.getByText(/Pagina \d+ de \d+/);

/** Busca una fila en la pagina actual y, si no esta, recorre las paginas con "Anterior"/"Siguiente". */
export async function findRowAcrossPages(page: Page, text: string | RegExp) {
  const row = page.getByRole('row').filter({ hasText: text });
  const current = async () => {
    // La paginacion solo se pinta cuando termino de cargar la pagina.
    await expect(pageLabel(page).or(page.getByText('Aun no hay'))).toBeVisible();
    const t = (await pageLabel(page).count()) ? await pageLabel(page).innerText() : 'Pagina 1 de 1';
    return Number(/Pagina (\d+)/.exec(t)![1]);
  };
  const go = async (dir: 'Siguiente' | 'Anterior') => {
    const btn = page.getByRole('button', { name: new RegExp(`^${dir}$`) });
    if (!(await btn.isEnabled())) return false;
    const before = await current();
    const target = before + (dir === 'Siguiente' ? 1 : -1);
    // Espera la respuesta de ESA pagina antes de seguir (evita leer la tabla a medio cargar).
    await Promise.all([page.waitForResponse((r) => new RegExp(`[?&]page=${target}(&|$)`).test(r.url())), btn.click()]);
    await expect(page.getByText(new RegExp(`Pagina ${target} de`))).toBeVisible();
    return true;
  };
  await current();
  // el menu Radix abierto marca el resto de la pagina aria-hidden: espera a que cierre
  await expect(page.getByRole('menu')).toHaveCount(0);
  if (await row.count()) return row.first();
  // hacia adelante
  while (await go('Siguiente')) if (await row.count()) return row.first();
  // volver al inicio y buscar de nuevo (por si la fila estaba en una pagina previa)
  while (await go('Anterior')) if (await row.count()) return row.first();
  throw new Error(`fila no encontrada: ${text}`);
}

/** Click en Siguiente/Anterior reintentando si el primer click se pierde (re-montaje de `next dev`). */
export async function clickUntilPage(page: Page, dir: 'Siguiente' | 'Anterior', target: number) {
  await expect(async () => {
    const label = page.getByText(new RegExp(`Pagina ${target} de`));
    if (!(await label.isVisible())) await page.getByRole('button', { name: dir, exact: true }).click({ timeout: 2000 });
    await expect(label).toBeVisible({ timeout: 3000 });
  }).toPass({ timeout: 20_000 });
}
