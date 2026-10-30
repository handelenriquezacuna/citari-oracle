import * as fs from 'fs';
import * as path from 'path';

export const API = process.env.API_URL ?? 'http://localhost:8000/api/v1';
export const SLUG = process.env.TENANT_SLUG ?? 'salon-linda';
export const OWNER = { email: process.env.OWNER_EMAIL ?? 'adriana.ramirez@email.com', password: 'bowner123' };
export const SUPERADMIN = { email: 'handel.enriquez@citari.admin', password: 'Admin123' };

const STATE_FILE = path.join(__dirname, '.state.json');

/** Estado compartido entre specs 01..04 (el codigo de reserva viaja de un journey al siguiente). */
export function readState(): Record<string, any> {
  try { return JSON.parse(fs.readFileSync(STATE_FILE, 'utf8')); } catch { return {}; }
}
export function writeState(patch: Record<string, any>) {
  fs.writeFileSync(STATE_FILE, JSON.stringify({ ...readState(), ...patch }, null, 2));
}

export const rnd = (n: number) => Math.floor(Math.random() * n);
export const pad = (n: number) => String(n).padStart(2, '0');
export const RUN = `${Date.now().toString(36)}${rnd(1296).toString(36)}`;

/** Fecha futura aleatoria de 2027 + hora/minuto aleatorios (unicos por corrida). */
export function randomSlot() {
  const d = new Date(Date.UTC(2027, rnd(12), 1 + rnd(28)));
  const hour = 8 + rnd(8);
  const minute = rnd(60);
  const dur = 60; // el servicio dura 50 min: el API publico oculta turnos mas cortos
  const end = hour * 60 + minute + dur;
  return {
    blockDate: `${d.getUTCFullYear()}-${pad(d.getUTCMonth() + 1)}-${pad(d.getUTCDate())}`,
    startTime: `${pad(hour)}:${pad(minute)}`,
    endTime: `${pad(Math.floor(end / 60))}:${pad(end % 60)}`,
  };
}

export type Block = { availabilityBlockId: number; blockDate: string; startTime: string; endTime: string; locationId: number; locationName: string };

async function call(method: string, url: string, token?: string, body?: unknown) {
  const res = await fetch(`${API}${url}`, {
    method,
    headers: { ...(body ? { 'content-type': 'application/json' } : {}), ...(token ? { authorization: `Bearer ${token}` } : {}) },
    body: body ? JSON.stringify(body) : undefined,
  });
  const text = await res.text();
  let json: any; try { json = text ? JSON.parse(text) : undefined; } catch { json = text; }
  return { status: res.status, json };
}
export const apiCall = call;

export async function login(creds = OWNER, role: 'owner' | 'superadmin' = 'owner'): Promise<string> {
  const r = await call('POST', '/auth/login', undefined, { ...creds, role });
  if (r.status !== 200) throw new Error(`login ${creds.email} -> ${r.status} ${JSON.stringify(r.json)}`);
  return r.json.accessToken;
}

export async function ownerContext() {
  const token = await login();
  const [services, locations] = await Promise.all([call('GET', '/services', token), call('GET', '/locations', token)]);
  return { token, service: services.json.items[0], location: locations.json.items[0] };
}

/** Crea un turno futuro (2027) por API; reintenta si choca con uno existente. */
export async function createFutureBlock(token: string, locationId: number): Promise<Block> {
  for (let i = 0; i < 10; i++) {
    const s = randomSlot();
    const r = await call('POST', '/availability-blocks', token, { locationId, ...s });
    if (r.status === 201 || r.status === 200) return r.json;
  }
  throw new Error('no se pudo crear un turno futuro');
}

export function trackingCode(text: string) {
  return /CITARI-[A-Z0-9]{5,8}/.exec(text)?.[0];
}
