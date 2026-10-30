"use client";

import { useCallback, useEffect, useState } from "react";
import { ApiError, apiGet, isMockMode } from "@/lib/api";
import type { Page } from "@/types/page";

function unwrap<T>(res: Page<T> | T[]): T[] {
  return Array.isArray(res) ? res : res.items;
}

/** GET a list endpoint, tolerating both PageResponse<T> and plain arrays. */
export async function apiList<T>(path: string): Promise<T[]> {
  return unwrap(await apiGet<Page<T> | T[]>(path));
}

function withParams(path: string, params: Record<string, number>): string {
  const qs = Object.entries(params).map(([k, v]) => `${k}=${v}`).join("&");
  return `${path}${path.includes("?") ? "&" : "?"}${qs}`;
}

/** GET a paged list keeping page/pageSize/total. */
export async function apiPage<T>(path: string, page: number, pageSize: number): Promise<Page<T>> {
  const res = await apiGet<Page<T> | T[]>(withParams(path, { page, pageSize }));
  if (Array.isArray(res)) return { items: res, page, pageSize, total: res.length };
  return res;
}

/** Mensaje legible: `detail` del API mas los mensajes por campo si hay `errors`. */
export function errMessage(err: unknown, fallback: string): string {
  if (!(err instanceof ApiError)) return fallback;
  const base = err.detail || err.title || fallback;
  if (!err.errors.length) return base;
  return `${base} ${err.errors.map((e) => `${e.field}: ${e.message}`).join(". ")}`;
}

/**
 * Loads a paged list resource. In mock mode returns `mock` synchronously;
 * in api mode starts empty+loading and fetches `path` with page/pageSize.
 *
 * `mock` must be a stable reference (module-level constant).
 */
export function useResource<T>(path: string, mock: T[], options: { pageSize?: number } = {}) {
  const pageSize = options.pageSize ?? 20;
  const [items, setItems] = useState<T[]>(() => (isMockMode() ? mock : []));
  const [loading, setLoading] = useState(!isMockMode());
  const [error, setError] = useState<string | null>(null);
  const [page, setPage] = useState(1);
  const [total, setTotal] = useState(() => (isMockMode() ? mock.length : 0));

  const reload = useCallback(() => {
    if (isMockMode()) {
      setItems(mock);
      setTotal(mock.length);
      setLoading(false);
      return;
    }
    setLoading(true);
    apiPage<T>(path, page, pageSize)
      .then((res) => {
        setItems(res.items);
        setTotal(res.total);
        setError(null);
      })
      .catch((err) => setError(errMessage(err, "No se pudo cargar la informacion.")))
      .finally(() => setLoading(false));
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [path, page, pageSize]);

  useEffect(() => {
    reload();
  }, [reload]);

  const totalPages = Math.max(1, Math.ceil(total / pageSize));
  return { items, setItems, loading, error, setError, reload, page, setPage, pageSize, total, totalPages };
}

/** Same shape as `mock` with zeroed numbers / empty strings (no fake data in api mode). */
function blankLike<T>(mock: T): T {
  if (typeof mock !== "object" || mock === null || Array.isArray(mock)) return mock;
  const out: Record<string, unknown> = {};
  for (const [k, v] of Object.entries(mock)) {
    out[k] = typeof v === "number" ? 0 : typeof v === "string" ? "" : Array.isArray(v) ? [] : v;
  }
  return out as T;
}

/** Single-object variant of {@link useResource} (e.g. the dashboard summary). */
export function useResourceOne<T>(path: string, mock: T) {
  const [data, setData] = useState<T>(() => (isMockMode() ? mock : blankLike(mock)));
  const [loading, setLoading] = useState(!isMockMode());
  const [error, setError] = useState<string | null>(null);

  useEffect(() => {
    if (isMockMode()) {
      setData(mock);
      setLoading(false);
      return;
    }
    setLoading(true);
    apiGet<T>(path)
      .then((row) => {
        setData(row);
        setError(null);
      })
      .catch((err) => setError(errMessage(err, "No se pudo cargar la informacion.")))
      .finally(() => setLoading(false));
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [path]);

  return { data, loading, error };
}
