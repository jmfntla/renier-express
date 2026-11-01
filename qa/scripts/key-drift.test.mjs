/**
 * Unit tests for the drift checker's tolerance rules.
 *
 * `resolves()` is the whole value of `npm run key-drift`: it decides whether a
 * flow selector has a key behind it. Both directions are dangerous. Too
 * strict and the check cries drift over a Maestro regex that is perfectly
 * valid, so people stop trusting it; too loose and it returns green for a
 * selector that will miss on the device, which is the failure it exists to
 * prevent. The second kind is silent, so most of these tests are negatives.
 *
 * Run with: npm run test:keys
 */

import { test } from 'node:test';
import assert from 'node:assert/strict';

import { appKeys, flowIds, resolves } from './key-drift.mjs';

const keys = {
  statics: new Set(['login.email', 'login.submit', 'nav.settings', 'nav.profile']),
  prefixes: new Set(['nav.', 'admin.batch.assign.', 'admin.members.suspend.']),
};

test('a literal id that exists resolves', () => {
  assert.ok(resolves('login.email', keys));
});

test('a literal id that does not exist is drift', () => {
  assert.equal(resolves('login.emai', keys), false);
  assert.equal(resolves('login.email.extra', keys), false);
});

test('env interpolation resolves against its builder prefix', () => {
  assert.ok(resolves('admin.batch.assign.${E2E_BATCH_ID}', keys));
});

test('env interpolation on an unknown prefix is still drift', () => {
  // The trap this guards: anything containing ${...} is tempting to wave
  // through because its final value is unknown at check time. The prefix is
  // knowable, so it gets checked.
  assert.equal(resolves('admin.batch.unassign.${E2E_BATCH_ID}', keys), false);
});

test('a builder-produced id resolves through its prefix', () => {
  // TestKeys.navItem('Manage') -> 'nav.manage', which appears nowhere as a
  // literal in the Dart source.
  assert.ok(resolves('nav.manage', keys));
});

test('a Maestro regex resolves when it matches a real id', () => {
  assert.ok(resolves('nav.(settings|profile)', keys));
  assert.ok(resolves('login.*', keys));
});

test('a Maestro regex that matches nothing is drift', () => {
  assert.equal(resolves('rider.(start|finish)', keys), false);
});

test('a wildcard resolves against a builder prefix', () => {
  assert.ok(resolves('admin.members.suspend.*', keys));
});

test('an unparseable regex is drift, not a crash', () => {
  // `new RegExp('^nav.(unclosed$')` throws; the checker must report drift
  // rather than take the whole run down.
  assert.equal(resolves('nav.(unclosed', keys), false);
});

test('a regex cannot be anchored loosely', () => {
  // `^...$` matters: 'ogin.*' must not match 'login.email' the way an
  // unanchored search would.
  assert.equal(resolves('ogin.*', keys), false);
});

test('the real vocabulary and the real flows agree', () => {
  // The end-to-end assertion, over the repository's own files rather than the
  // fixture above: every id a flow selects has a key behind it. This is the
  // same thing `npm run key-drift` prints, pinned so a rename in
  // test_keys.dart fails the suite instead of only the script nobody ran.
  const real = appKeys();
  const flows = flowIds();
  assert.ok(real.statics.size > 100, `expected a populated vocabulary, got ${real.statics.size}`);
  assert.ok(flows.size > 0, 'expected the flows to select at least one id');

  const drifted = [...flows.keys()].filter((id) => !resolves(id, real));
  assert.deepEqual(drifted, [], `flow selectors with no matching key: ${drifted.join(', ')}`);
});
