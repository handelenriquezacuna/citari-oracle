import { apiGet } from "@/lib/api";
import type { Page } from "@/types/page";

/** Trae todas las paginas de un listado (pageSize 100) hasta cubrir `total`. */
export async function apiListAll<T>(path: string, pageSize = 100, maxPages = 50): Promise<T[]> {
  const sep = path.includes("?") ? "&" : "?";
  const all: T[] = [];
  for (let page = 1; page <= maxPages; page++) {
    const res = await apiGet<Page<T> | T[]>(`${path}${sep}page=${page}&pageSize=${pageSize}`);
    if (Array.isArray(res)) return res;
    all.push(...res.items);
    if (res.items.length < pageSize || all.length >= res.total) break;
  }
  return all;
}

/** Ejecuta `worker` sobre `items` con a lo sumo `limit` en vuelo. */
export async function runPool<T>(items: T[], limit: number, worker: (item: T) => Promise<void>): Promise<void> {
  let next = 0;
  const lanes = Array.from({ length: Math.min(limit, items.length) }, async () => {
    while (next < items.length) {
      const i = next++;
      await worker(items[i]);
    }
  });
  await Promise.all(lanes);
}
