/**
 * HTTP client for the objective verification suite.
 *
 * Every request carries the run id so anything this suite creates on a shared
 * environment stays identifiable and can be torn down afterwards. Unlike the
 * app's own client, this one never throws on a non-2xx response: the status
 * code IS the assertion in most of these cases.
 */

export type Role = 'admin' | 'member' | 'rider';

export interface RawResponse {
  status: number;
  ok: boolean;
  body: unknown;
  text: string;
  durationMs: number;
}

export interface ClientOptions {
  baseUrl: string;
  runId: string;
  /**
   * Send `X-Test-Run-Id` on every request.
   *
   * OFF by default, and that default is load-bearing. A tagged request sees
   * only rows carrying the same tag, and an untagged request sees only
   * untagged rows - so a suite that tags everything reports on an empty
   * parallel universe and calls it a clean environment. Worse, batch
   * generation deliberately ignores tagged stops, so anything seeded under a
   * tag can never be batched, routed or counted on the dashboard.
   *
   * Turn it on only to isolate throwaway rows for a case that does not need
   * batching, and remember nothing tagged will appear in analytics.
   */
  scoped?: boolean;
  timeoutMs?: number;
}

export class ApiClient {
  private readonly baseUrl: string;
  private readonly runId: string;
  private readonly scoped: boolean;
  private readonly timeoutMs: number;
  private readonly tokens = new Map<string, string>();

  constructor(options: ClientOptions) {
    this.baseUrl = options.baseUrl.trim().replace(/\/$/, '');
    this.runId = options.runId;
    this.scoped = options.scoped ?? false;
    this.timeoutMs = options.timeoutMs ?? 20_000;
  }

  /** Raw request. Never throws on HTTP status - callers assert on it. */
  async request(
    method: string,
    path: string,
    options: { token?: string; body?: unknown; headers?: Record<string, string> } = {},
  ): Promise<RawResponse> {
    const headers = new Headers({
      Accept: 'application/json',
      ...(this.scoped ? { 'X-Test-Run-Id': this.runId } : {}),
      ...options.headers,
    });
    if (options.body !== undefined) {
      headers.set('Content-Type', 'application/json');
    }
    if (options.token) {
      headers.set('Authorization', `Bearer ${options.token}`);
    }

    const started = performance.now();
    const controller = new AbortController();
    const timer = setTimeout(() => controller.abort(), this.timeoutMs);

    try {
      const response = await fetch(`${this.baseUrl}${path}`, {
        method,
        headers,
        body: options.body === undefined ? undefined : JSON.stringify(options.body),
        signal: controller.signal,
      });
      const text = await response.text();
      let body: unknown = null;
      try {
        body = text ? JSON.parse(text) : null;
      } catch {
        body = text;
      }
      return {
        status: response.status,
        ok: response.ok,
        body: unwrap(body),
        text,
        durationMs: Math.round(performance.now() - started),
      };
    } catch (error) {
      const aborted = error instanceof Error && error.name === 'AbortError';
      return {
        status: aborted ? 408 : 0,
        ok: false,
        body: null,
        text: aborted ? `timeout after ${this.timeoutMs}ms` : String(error),
        durationMs: Math.round(performance.now() - started),
      };
    } finally {
      clearTimeout(timer);
    }
  }

  /**
   * Logs in and caches the token for the rest of the run. Throws on failure:
   * a suite that cannot authenticate has nothing meaningful to report, and a
   * cascade of misleading 401s is worse than one clear error.
   */
  async tokenFor(role: Role, credentials: { email: string; password: string }): Promise<string> {
    const cached = this.tokens.get(role);
    if (cached) return cached;

    const response = await this.request('POST', '/auth/login', {
      body: { email: credentials.email, password: credentials.password },
    });
    if (!response.ok) {
      throw new Error(
        `Could not log in as ${role} (${credentials.email}): ` +
          `${response.status} ${response.text.slice(0, 300)}`,
      );
    }
    const token = readToken(response.body);
    if (!token) {
      throw new Error(`Login as ${role} returned no access token: ${response.text.slice(0, 300)}`);
    }
    this.tokens.set(role, token);
    return token;
  }

  /** Forgets a cached token, so the next call re-authenticates. */
  forget(role: Role): void {
    this.tokens.delete(role);
  }
}

/** The API wraps successful payloads as { success, data, timestamp }. */
function unwrap(body: unknown): unknown {
  if (body && typeof body === 'object' && !Array.isArray(body) && 'data' in body) {
    return (body as { data: unknown }).data;
  }
  return body;
}

function readToken(body: unknown): string | undefined {
  if (!body || typeof body !== 'object') return undefined;
  const record = body as Record<string, unknown>;
  for (const key of ['accessToken', 'access_token', 'token']) {
    const value = record[key];
    if (typeof value === 'string' && value.length > 0) return value;
  }
  return undefined;
}
