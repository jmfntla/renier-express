/**
 * Unit tests for the pure half of the device driver.
 *
 * The driver itself needs a handset, so the parts that can go wrong silently
 * are isolated here: the dump parser and the selector match. A bad `bounds`
 * parse taps the wrong place, and an over-eager `matches` taps the wrong
 * widget — both look like "the app did something odd" rather than like a tool
 * bug, which is exactly why they are worth pinning down.
 *
 * Run with: npm run test:device
 */

import { test } from 'node:test';
import assert from 'node:assert/strict';

import { attr, matches, parseBounds, parseNodes } from './ui.mjs';

const DUMP = `<?xml version='1.0' encoding='UTF-8'?>
<hierarchy rotation="0">
  <node index="0" text="" resource-id="" class="android.widget.FrameLayout" bounds="[0,0][1080,2400]">
    <node index="0" text="Sign in" resource-id="login.submit" class="android.widget.Button" clickable="true" bounds="[48,1200][1032,1320]" />
    <node index="1" text="" content-desc="Email" resource-id="login.email" class="android.widget.EditText" clickable="true" bounds="[48,900][1032,1012]" />
    <node index="2" text="Renier Express" resource-id="" class="android.widget.TextView" clickable="false" bounds="[48,400][1032,460]" />
  </node>
</hierarchy>`;

test('parseBounds derives the centre of a rect', () => {
  assert.deepEqual(parseBounds('[48,1200][1032,1320]'), {
    x1: 48,
    y1: 1200,
    x2: 1032,
    y2: 1320,
    cx: 540,
    cy: 1260,
  });
});

test('parseBounds tolerates the off-screen negatives uiautomator emits', () => {
  // A node scrolled above the viewport reports a negative y. Returning null
  // here would make scrollUntil() give up on a target that merely needs
  // scrolling into view.
  const b = parseBounds('[-120,-48][960,64]');
  assert.equal(b.cx, 420);
  assert.equal(b.cy, 8);
});

test('parseBounds returns null rather than NaN coordinates', () => {
  // The guard that matters: a null bounds is reported as "no usable node",
  // whereas NaN would be passed to `input tap` and tap nothing at all.
  for (const raw of ['', undefined, 'null', '[0,0]', '[a,b][c,d]']) {
    assert.equal(parseBounds(raw), null, `expected null for ${JSON.stringify(raw)}`);
  }
});

test('parseNodes flattens every node, not just the leaves', () => {
  const nodes = parseNodes(DUMP);
  assert.equal(nodes.length, 4);
  assert.deepEqual(
    nodes.map((n) => n.id),
    ['', 'login.submit', 'login.email', ''],
  );
});

test('parseNodes keeps text, content-desc, class and clickability apart', () => {
  const email = parseNodes(DUMP).find((n) => n.id === 'login.email');
  assert.equal(email.text, '');
  assert.equal(email.desc, 'Email');
  assert.equal(email.cls, 'android.widget.EditText');
  assert.equal(email.clickable, true);

  const heading = parseNodes(DUMP).find((n) => n.text === 'Renier Express');
  assert.equal(heading.clickable, false, 'clickable is only true for the literal "true"');
});

test('parseNodes returns an empty list for a dump with no nodes', () => {
  // tree() treats a nodeless dump as a retry, so this must not throw.
  assert.deepEqual(parseNodes('<hierarchy rotation="0" />'), []);
  assert.deepEqual(parseNodes(''), []);
});

test('attr does not bleed one attribute into the next', () => {
  const node = '<node text="" resource-id="login.email" class="EditText" />';
  assert.equal(attr(node, 'resource-id'), 'login.email');
  assert.equal(attr(node, 'text'), '');
  assert.equal(attr(node, 'missing'), '');
});

test('matches accepts the bare id and the package-qualified forms', () => {
  const node = { id: 'com.renierexpress.renier_express:id/login.email' };
  assert.ok(matches(node, 'com.renierexpress.renier_express:id/login.email'));
  assert.ok(matches(node, 'login.email'), 'suffix after / must match');
  assert.ok(matches({ id: 'pkg:login.email' }, 'login.email'), 'suffix after : must match');
});

test('matches does not fire on a partial segment', () => {
  // `login.email` must not pick up `login.email_confirm`, and a node with no
  // id at all must never match: most nodes in a dump are unidentified, and
  // find() returns the first match.
  assert.equal(matches({ id: 'login.email_confirm' }, 'login.email'), false);
  assert.equal(matches({ id: 'xlogin.email' }, 'login.email'), false);
  assert.equal(matches({ id: '' }, 'login.email'), false);
  assert.equal(matches({ id: undefined }, 'login.email'), false);
});
