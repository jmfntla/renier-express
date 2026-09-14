/**
 * Reads the order status machine out of the backend source.
 *
 *   node qa/scripts/extract-transitions.mjs   # machine-readable, on stdout
 *
 * Like extract-routes.mjs, this is a reader and nothing else: no server, no
 * database, no network. RX-O5-TC-01 imports `transitionsInSource` so the suite
 * never carries its own copy of the table.
 *
 * A copy is what this replaces. The suite used to hold a hand-written mirror of
 * STATUS_TRANSITIONS, and when `assigned -> batched` was added as the undo edge
 * for unconfirming a batch, the mirror stayed behind and the run reported a
 * defect against a system that was behaving correctly. That is the second time
 * a duplicated rule has cost a run; the rule lives in one place now.
 *
 * Deriving the table does NOT make the test circular. The table is a
 * declaration; the test drives the running API and proves the two agree. A
 * backend that accepts an edge its own table forbids still fails, which is the
 * defect this case exists to catch. What can no longer happen is the suite
 * failing because the declaration moved.
 */

import { readFileSync } from 'node:fs';
import { dirname, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

// Derived from this file's own location, never hardcoded - see extract-routes.mjs.
const ROOT = resolve(dirname(fileURLToPath(import.meta.url)), '../..');
const TABLE_FILE = resolve(ROOT, 'backend/src/common/constants/status-transitions.ts');
const TYPES_FILE = resolve(ROOT, 'backend/src/store/types.ts');

/** Strips block and line comments so the prose around the table is not parsed. */
function stripComments(text) {
  return text.replace(/\/\*[\s\S]*?\*\//g, '').replace(/\/\/[^\n]*/g, '');
}

/** Every value of the OrderStatus union, in declaration order. */
export function statusesInSource() {
  const src = readFileSync(TYPES_FILE, 'utf8');
  const match = stripComments(src).match(/export type OrderStatus\s*=([\s\S]*?);/);
  if (!match) {
    throw new Error(`Could not find the OrderStatus union in ${TYPES_FILE}`);
  }
  const statuses = [...match[1].matchAll(/'([a-z_]+)'/g)].map((m) => m[1]);
  if (statuses.length === 0) {
    throw new Error(`Parsed the OrderStatus union in ${TYPES_FILE} but found no members`);
  }
  return statuses;
}

/**
 * The legal transition table as the backend declares it.
 *
 * @returns {Record<string, string[]>} current status -> statuses it may move to.
 */
export function transitionsInSource() {
  const src = stripComments(readFileSync(TABLE_FILE, 'utf8'));

  const declaration = src.indexOf('export const STATUS_TRANSITIONS');
  if (declaration === -1) {
    throw new Error(`Could not find STATUS_TRANSITIONS in ${TABLE_FILE}`);
  }
  const open = src.indexOf('{', declaration);
  if (open === -1) {
    throw new Error(`STATUS_TRANSITIONS in ${TABLE_FILE} has no object literal`);
  }

  // Brace-match rather than stopping at the first `}`, so a nested literal
  // added later truncates nothing.
  let depth = 0;
  let close = -1;
  for (let i = open; i < src.length; i += 1) {
    if (src[i] === '{') depth += 1;
    else if (src[i] === '}') {
      depth -= 1;
      if (depth === 0) { close = i; break; }
    }
  }
  if (close === -1) {
    throw new Error(`STATUS_TRANSITIONS in ${TABLE_FILE} is not brace-balanced`);
  }

  const transitions = {};
  for (const entry of src.slice(open + 1, close).matchAll(/([a-z_]+)\s*:\s*\[([^\]]*)\]/g)) {
    transitions[entry[1]] = [...entry[2].matchAll(/'([a-z_]+)'/g)].map((m) => m[1]);
  }

  // The table is only useful to a test if it is complete. A key the parser
  // missed would quietly shrink the illegal half of the matrix - the half the
  // test exists to drive - so a mismatch against the union is an error, not a
  // smaller run.
  const statuses = statusesInSource();
  const missing = statuses.filter((status) => !(status in transitions));
  const extra = Object.keys(transitions).filter((status) => !statuses.includes(status));
  if (missing.length || extra.length) {
    throw new Error(
      `STATUS_TRANSITIONS does not line up with the OrderStatus union` +
        (missing.length ? ` - no entry for ${missing.join(', ')}` : '') +
        (extra.length ? ` - unknown status ${extra.join(', ')}` : ''),
    );
  }

  // An unknown target is the same problem from the other side: it would be
  // counted as illegal and probed, and the failure would read as a backend
  // defect rather than a typo in the table.
  for (const [status, targets] of Object.entries(transitions)) {
    const unknown = targets.filter((target) => !statuses.includes(target));
    if (unknown.length) {
      throw new Error(`STATUS_TRANSITIONS.${status} names unknown status ${unknown.join(', ')}`);
    }
  }

  return transitions;
}

// Only run when invoked directly, so the suite can import the readers.
if (process.argv[1] && resolve(process.argv[1]) === resolve(fileURLToPath(import.meta.url))) {
  const transitions = transitionsInSource();
  const edges = Object.values(transitions).reduce((sum, list) => sum + list.length, 0);
  console.log(JSON.stringify(transitions, null, 1));
  console.error(`extracted ${edges} legal edges across ${Object.keys(transitions).length} statuses`);
}
