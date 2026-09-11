/**
 * Paged list reading.
 *
 * The admin list endpoints cap `limit` at 200 and answer 400 above it - which
 * a reconciliation case must not paper over, because an empty list compared
 * against a dashboard figure looks exactly like a dashboard that invented its
 * numbers. Everything that counts rows goes through here.
 */

import type { ApiClient } from './http.ts';

const MAX_LIMIT = 200;

export interface PagedResult {
  rows: Array<Record<string, unknown>>;
  /** What the server says the full count is, when it says so. */
  total: number;
  /** True when every row the server reports was actually read. */
  complete: boolean;
}

export async function listAll(
  api: ApiClient,
  path: string,
  token: string,
  options: { max?: number } = {},
): Promise<PagedResult> {
  const ceiling = options.max ?? 2000;
  const rows: Array<Record<string, unknown>> = [];
  let total = 0;
  let offset = 0;

  for (;;) {
    const separator = path.includes('?') ? '&' : '?';
    const response = await api.request(
      'GET',
      `${path}${separator}limit=${MAX_LIMIT}&offset=${offset}`,
      { token },
    );
    if (!response.ok) {
      return { rows, total: total || rows.length, complete: false };
    }

    const body = response.body;
    const page = Array.isArray(body)
      ? (body as Array<Record<string, unknown>>)
      : ((body as { items?: Array<Record<string, unknown>> } | null)?.items ?? []);

    const reported = (body as { total?: number } | null)?.total;
    if (typeof reported === 'number') total = reported;

    rows.push(...page);

    const more = page.length === MAX_LIMIT && rows.length < (total || Infinity);
    if (!more || rows.length >= ceiling) break;
    offset += MAX_LIMIT;
  }

  if (!total) total = rows.length;
  return { rows, total, complete: rows.length >= total };
}
