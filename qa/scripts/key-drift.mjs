#!/usr/bin/env node
/**
 * Do the ids the Maestro flows select on still exist in the app?
 *
 *   node qa/scripts/key-drift.mjs
 *
 * A flow that targets `id: "login.submit"` fails at runtime, on a device, after
 * a login and several screens, if someone renames that key. This turns that
 * into a static check that runs in a second.
 *
 * Both halves are read straight from source — flows/*.yaml and
 * mobile/lib/config/test_keys.dart — so there is no second list to maintain.
 *
 * Exit 0 clean, 1 on drift.
 */

import { readFileSync, readdirSync, statSync } from 'node:fs';
import { pathToFileURL } from 'node:url';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

const REPO = resolve(dirname(fileURLToPath(import.meta.url)), '../..');
const FLOWS = join(REPO, 'flows');
const KEYS = join(REPO, 'mobile/lib/config/test_keys.dart');
const LIB = join(REPO, 'mobile/lib');

function walk(dir, out = []) {
  for (const entry of readdirSync(dir)) {
    const full = join(dir, entry);
    if (statSync(full).isDirectory()) walk(full, out);
    else out.push(full);
  }
  return out;
}

/** Every `id: "..."` a flow selects on. */
export function flowIds() {
  const ids = new Map();
  for (const file of walk(FLOWS).filter((f) => f.endsWith('.yaml'))) {
    for (const m of readFileSync(file, 'utf8').matchAll(/id:\s*"([^"]+)"/g)) {
      if (!ids.has(m[1])) ids.set(m[1], []);
      ids.get(m[1]).push(file.slice(REPO.length + 1));
    }
  }
  return ids;
}

/**
 * Static ids, plus the prefixes of the dynamic builders.
 *
 * A builder like `ValueKey('admin.batch.assign.$batchId')` can produce any id
 * under `admin.batch.assign.`, so the prefix is what a flow can legitimately
 * match against with an interpolation or a wildcard.
 */
export function appKeys() {
  const dart = readFileSync(KEYS, 'utf8');
  const statics = new Set();
  const prefixes = new Set();

  for (const m of dart.matchAll(/ValueKey\(\s*'([^']+)'\s*,?\s*\)/g)) statics.add(m[1]);
  for (const m of dart.matchAll(/ValueKey\(\s*'([^']*?)\$/g)) {
    if (m[1]) prefixes.add(m[1]);
  }
  // Keys declared inline in widgets rather than in TestKeys (e.g. dialog.*).
  for (const file of walk(LIB).filter((f) => f.endsWith('.dart'))) {
    for (const m of readFileSync(file, 'utf8').matchAll(/ValueKey\(\s*'([^']+)'\s*,?\s*\)/g))
      statics.add(m[1]);
  }
  return { statics, prefixes };
}

/**
 * Maestro selectors are not plain strings: they take regex (`admin.members.suspend.*`,
 * `nav.(settings|profile)`) and env interpolation (`admin.batch.assign.${E2E_BATCH_ID}`).
 * Resolve those against the static ids and the dynamic prefixes.
 */
export function resolves(selector, { statics, prefixes }) {
  if (statics.has(selector)) return true;

  const interpolated = selector.includes('${');
  const base = selector.split('${')[0].replace(/\.$/, '');
  if (interpolated && [...prefixes].some((p) => p.replace(/\.$/, '') === base)) return true;

  const looksRegex = /[*()|\[\]]/.test(selector);

  // Validity is settled before anything else can accept the selector. A
  // malformed regex such as `nav.(unclosed` matches nothing on the device,
  // but it does start with the builder prefix `nav.`, so the prefix rule
  // below would otherwise wave it through as a builder-produced id -- a green
  // check for a selector that cannot resolve, which is the one outcome this
  // script exists to prevent.
  let re = null;
  if (looksRegex) {
    try {
      re = new RegExp(`^${selector}$`);
    } catch {
      return false;
    }
  }

  // A plain selector can still come from a builder: TestKeys.navItem('Manage')
  // yields 'nav.manage', which no static literal in the source will ever
  // show. A valid regex may equally sit under a builder prefix, as
  // `nav.(settings|profile)` does.
  if (!interpolated && [...prefixes].some((p) => selector.startsWith(p))) return true;

  if (re) {
    if ([...statics].some((id) => re.test(id))) return true;
    // `admin.members.suspend.*` against the prefix `admin.members.suspend.`
    const stem = selector.replace(/\.\*$/, '').replace(/\.$/, '');
    if ([...prefixes].some((p) => p.replace(/\.$/, '') === stem)) return true;
  }
  return false;
}

function main() {
  const keys = appKeys();
  const flows = flowIds();
  const drifted = [...flows.entries()].filter(([id]) => !resolves(id, keys));

  console.log(
    `\n  ${flows.size} ids selected by flows, ${keys.statics.size} static keys + ${keys.prefixes.size} dynamic prefixes in the app\n`,
  );

  if (drifted.length === 0) {
    console.log('  No drift: every flow selector resolves to a key in the app.\n');
    return 0;
  }

  console.log(`  ${drifted.length} selector(s) with no matching key:\n`);
  for (const [id, files] of drifted) {
    console.log(`    ${id}`);
    for (const f of [...new Set(files)]) console.log(`      used by ${f}`);
  }
  console.log('\n  Either the key was renamed in the app, or the flow has a typo.\n');
  return 1;
}

// Only run the check when invoked as a script; importing this file for its
// pure helpers (scripts/key-drift.test.mjs) must not exit the process.
if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  process.exit(main());
}
