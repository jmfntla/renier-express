import { readFileSync, writeFileSync } from 'node:fs';
const routes = JSON.parse(readFileSync(process.argv[2], 'utf8'));

const UUID = "'a1b2c3d4-e5f6-7890-abcd-ef1234567890'";
const SAMPLES = {
  ':id': UUID, ':orderId': UUID, ':riderId': UUID, ':batchId': UUID,
  ':date': "'2026-01-15'", ':token': "'qa-nonexistent-token'", ':name': "'logo.png'",
};

// Endpoints excluded from the automated negative matrix, with the reason.
const EXCLUDE = {
  '/admin/test/reset': 'env-gated by TestResetGuard, not by role',
  '/simulation': 'only mounted when SIMULATION_ENABLED=true',
};
const isExcluded = (p) =>
  EXCLUDE[p] ?? (p.startsWith('/simulation') ? 'only mounted when SIMULATION_ENABLED=true'
    : p.startsWith('/download') ? 'static asset route, no role policy' : null);

const fill = (p) => p.split('/').map((s) => (s.startsWith(':') ? (SAMPLES[s] ?? UUID) : s.length ? `'${s}'` : null))
  .filter(Boolean);

const lines = [];
for (const r of routes) {
  const authed = r.guards.some((g) => /AuthGuard/.test(g));
  const policy = !authed ? "'public'" : r.roles ? `[${r.roles.map((x) => `'${x}'`).join(', ')}]` : "'any-auth'";
  const skip = isExcluded(r.path);
  // Build the concrete path: quote literal segments, substitute params.
  const concrete = r.path.split('/').filter(Boolean)
    .map((s) => (s.startsWith(':') ? (SAMPLES[s] ?? UUID).slice(1, -1) : s));
  const url = '/' + concrete.join('/');
  lines.push(
    `  { method: '${r.method}', path: '${r.path}', url: '${url}', policy: ${policy},` +
    ` source: '${r.file}:${r.line}'${skip ? `, skip: ${JSON.stringify(skip)}` : ''} },`,
  );
}

const header = `/**
 * Access policy for every route the API exposes.
 *
 * GENERATED as a starting point by \`npm run routes\`, then REVIEWED BY HAND.
 * That distinction is the point: the generator reads what the decorators say,
 * and this file records what access SHOULD be. When the two disagree, one of
 * them is a defect - \`npm run qa -- --objective 2\` reports the drift rather
 * than quietly trusting the source.
 *
 * policy:
 *   'public'    no AuthGuard - reachable without a token, by design
 *   'any-auth'  any authenticated user, no role restriction
 *   ['admin']   only these roles; every other role must receive 403
 *
 * skip: this route is excluded from the negative matrix, with the reason.
 */

export type AccessPolicy = 'public' | 'any-auth' | Array<'admin' | 'member' | 'rider'>;

export interface RoutePolicy {
  method: string;
  /** Route pattern as declared, e.g. /admin/members/:id/verify */
  path: string;
  /** Concrete URL with sample ids substituted, safe to call. */
  url: string;
  policy: AccessPolicy;
  /** file:line the policy was read from, for when a failure needs chasing. */
  source: string;
  skip?: string;
}

export const ACCESS_MATRIX: RoutePolicy[] = [
`;
writeFileSync(process.argv[3], header + lines.join('\n') + '\n];\n');
console.error(`wrote ${lines.length} routes`);
