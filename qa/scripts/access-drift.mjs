/**
 * Compares the reviewed access policy against the decorators in the backend
 * source, and reports any difference.
 *
 *   node qa/scripts/access-drift.mjs          # human-readable, exits 1 on drift
 *   node qa/scripts/access-drift.mjs --json   # machine-readable
 *
 * This is a lint, not a test against a running system: it reads TypeScript
 * files and nothing else. No server, no database, no credentials, no network.
 * That is why it can run on every pull request in seconds, and why it lives
 * here rather than inside the API suite, which health-checks its target before
 * doing anything.
 *
 * RX-O2-TC-12 in the API suite imports `findDrift` from this file so the two
 * cannot disagree about what "drift" means.
 *
 * The point of a reviewed file rather than trusting the source directly:
 * extracting the decorators tells you what access control SAYS, not what it
 * SHOULD say. When the two differ, one of them is a defect, and a human has to
 * decide which. Until then the run stops.
 */

import { execFileSync } from 'node:child_process';
import { dirname, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

const HERE = dirname(fileURLToPath(import.meta.url));
const EXTRACTOR = resolve(HERE, 'extract-routes.mjs');

/** Normalises a policy to a comparable string. */
function policyKey(policy) {
  return Array.isArray(policy) ? [...policy].sort().join('+') : policy;
}

/** Reads the current decorators out of the backend controllers. */
export function policiesInSource() {
  const routes = JSON.parse(execFileSync('node', [EXTRACTOR], { encoding: 'utf8' }));
  return new Map(
    routes.map((route) => {
      const authed = route.guards.some((guard) => /AuthGuard/.test(guard));
      const policy = !authed ? 'public' : route.roles ? [...route.roles].sort().join('+') : 'any-auth';
      return [`${route.method} ${route.path}`, policy];
    }),
  );
}

/**
 * @returns {{changed: Array, removed: Array, added: Array}} - `changed` is a
 * route whose policy no longer matches, `removed` is one the matrix reviews but
 * source no longer declares, `added` is one source declares that nobody has
 * reviewed.
 */
export function findDrift(matrix) {
  const live = policiesInSource();
  const changed = [];
  const removed = [];
  const added = [];

  for (const route of matrix) {
    const key = `${route.method} ${route.path}`;
    const expected = policyKey(route.policy);
    const actual = live.get(key);
    if (actual === undefined) {
      removed.push({ key, expected, source: route.source });
    } else if (actual !== expected) {
      changed.push({ key, expected, actual, source: route.source });
    }
  }

  const reviewed = new Set(matrix.map((route) => `${route.method} ${route.path}`));
  for (const [key, policy] of live) {
    if (!reviewed.has(key)) added.push({ key, policy });
  }

  return { changed, removed, added, total: matrix.length, inSource: live.size };
}

async function main() {
  // The matrix is TypeScript; import it through tsx, which qa already depends
  // on, rather than duplicating the data in a second format.
  const { ACCESS_MATRIX } = await import('../src/data/access-matrix.ts');
  const drift = findDrift(ACCESS_MATRIX);

  if (process.argv.includes('--json')) {
    console.log(JSON.stringify(drift, null, 2));
    process.exit(drift.changed.length + drift.removed.length + drift.added.length > 0 ? 1 : 0);
  }

  const problems = drift.changed.length + drift.removed.length + drift.added.length;

  if (problems === 0) {
    console.log(
      `\n  Access policy unchanged — ${drift.total} reviewed routes match ` +
        `${drift.inSource} in source.\n`,
    );
    process.exit(0);
  }

  console.error(`\n  Access control changed. ${problems} route(s) need review.\n`);

  for (const item of drift.changed) {
    console.error(`  CHANGED  ${item.key}`);
    console.error(`           reviewed as "${item.expected}", source now says "${item.actual}"`);
    console.error(`           ${item.source}`);
  }
  for (const item of drift.added) {
    console.error(`  NEW      ${item.key}`);
    console.error(`           declares "${item.policy}" and has never been reviewed`);
  }
  for (const item of drift.removed) {
    console.error(`  GONE     ${item.key}`);
    console.error(`           reviewed as "${item.expected}" but source no longer declares it`);
  }

  console.error(
    `\n  If the change is intentional, update qa/src/data/access-matrix.ts to\n` +
      `  match — reviewing each line rather than regenerating blindly, since\n` +
      `  that file is the record of what access SHOULD be.\n`,
  );
  process.exit(1);
}

// Only run when invoked directly, so RX-O2-TC-12 can import findDrift.
if (process.argv[1] && resolve(process.argv[1]) === resolve(fileURLToPath(import.meta.url))) {
  main().catch((error) => {
    console.error(`\n  access-drift could not run: ${error?.message ?? error}\n`);
    process.exit(2);
  });
}
