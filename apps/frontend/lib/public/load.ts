import { ApiError, apiGet } from "@/lib/api";

export type LoadResult<T> = { status: "ok"; data: T } | { status: "missing" } | { status: "error" };

/** SSR loader: 404 -> "missing" (caller uses notFound()); any other failure -> "error". */
export async function loadPublic<T>(path: string): Promise<LoadResult<T>> {
  try {
    return { status: "ok", data: await apiGet<T>(path) };
  } catch (err) {
    if (err instanceof ApiError && err.status === 404) return { status: "missing" };
    return { status: "error" };
  }
}

export const PUBLIC_LOAD_ERROR = "No pudimos cargar la informacion, intenta de nuevo.";

export const phonePattern = /^[0-9+()\-\s]{7,20}$/;
export const emailPattern = /^[^\s@]+@[^\s@]+\.[^\s@]+$/;
