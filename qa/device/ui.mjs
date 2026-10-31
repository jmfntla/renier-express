/**
 * Selector-based UI driving over ADB — no caller writes a coordinate.
 *
 * Everything here resolves a target out of the Android accessibility tree and
 * derives the tap point from that node's own bounds. That is only possible
 * because the app sets Semantics(identifier:) on its widgets via
 * mobile/lib/config/test_keys.dart, which Flutter maps to
 * AccessibilityNodeInfo.setViewIdResourceName and which surfaces here as
 * `resource-id`.
 *
 * No special build is needed. Flutter collects semantics only while some client
 * asks for them, and uiautomator's own connection counts as that client, so the
 * identifiers show up on the stock release APK. Measured on SM-A515F / Android
 * 13 against versionCode 12: identical identifier sets with and without a
 * `--dart-define=UI_AUTOMATION=true` build, from the first dump after a cold
 * start, with `settings get secure accessibility_enabled` still reporting 0.
 *
 * So when a selector misses, the cause is almost never "semantics are off" —
 * it is that the widget has no TestKeys wrapper, or the dump raced an
 * animation. `assertAutomatable()` separates those two.
 */

import { writeFileSync } from 'node:fs';
import { adb, adbBuffer, adbOrNull, sleep, PACKAGE } from './adb.mjs';

const DUMP_REMOTE = '/sdcard/rx-ui-dump.xml';

/** Parse `[x1,y1][x2,y2]` into a rect with a usable centre. */
export function parseBounds(raw) {
  const m = raw?.match(/\[(-?\d+),(-?\d+)\]\[(-?\d+),(-?\d+)\]/);
  if (!m) return null;
  const [x1, y1, x2, y2] = m.slice(1, 5).map(Number);
  return { x1, y1, x2, y2, cx: Math.round((x1 + x2) / 2), cy: Math.round((y1 + y2) / 2) };
}

export function attr(node, name) {
  const m = node.match(new RegExp(`${name}="([^"]*)"`));
  return m ? m[1] : '';
}

/**
 * Current accessibility tree as a flat node list.
 *
 * uiautomator refuses to dump while the window is still settling ("could not
 * get idle state"), which is routine right after a tap, so this retries rather
 * than turning a normal animation into a failure.
 */
export async function tree({ attempts = 4 } = {}) {
  for (let i = 0; i < attempts; i++) {
    const out = adbOrNull('shell', 'uiautomator', 'dump', DUMP_REMOTE) ?? '';
    if (out.includes('ERROR') || out.includes('could not get idle state')) {
      await sleep(600);
      continue;
    }
    const xml = adbOrNull('shell', 'cat', DUMP_REMOTE);
    if (!xml || !xml.includes('<node')) {
      await sleep(600);
      continue;
    }
    return parseNodes(xml);
  }
  throw new Error('uiautomator never returned a usable dump after ' + attempts + ' attempts.');
}

/**
 * Flatten a uiautomator XML dump into the node list the rest of this module
 * works on. Split out from `tree()` so the parsing can be tested without a
 * device attached — see device/parse.test.mjs.
 */
export function parseNodes(xml) {
  return (xml.match(/<node[^>]*>/g) ?? []).map((n) => ({
    id: attr(n, 'resource-id'),
    text: attr(n, 'text'),
    desc: attr(n, 'content-desc'),
    cls: attr(n, 'class'),
    clickable: attr(n, 'clickable') === 'true',
    bounds: parseBounds(attr(n, 'bounds')),
  }));
}

/** Does this node match the selector? Accepts the bare id or any suffix of it. */
export function matches(node, selector) {
  if (!node.id) return false;
  return node.id === selector || node.id.endsWith(`/${selector}`) || node.id.endsWith(`:${selector}`);
}

/** First node matching `selector`, or null. */
export async function find(selector, opts) {
  return (await tree(opts)).find((n) => matches(n, selector)) ?? null;
}

/** Every node carrying an app identifier — useful when a selector misses. */
export async function identifiers() {
  return [...new Set((await tree()).map((n) => n.id).filter((id) => id && !id.startsWith('android:')))];
}

/**
 * Fail early and legibly when the current screen offers nothing to select on.
 *
 * Distinguishes "this app exposes no identifiers at all" from "this particular
 * selector is wrong", which otherwise produce the same unhelpful timeout.
 */
export async function assertAutomatable() {
  const ids = await identifiers();
  if (ids.length === 0) {
    throw new Error(
      'The accessibility tree carries no app identifiers on this screen.\n\n' +
        'Check, in order:\n' +
        '  - is the app actually in the foreground? A system dialog (Samsung\n' +
        '    MTP "Allow access to phone data?", a permission prompt) owns the\n' +
        '    window and dumps as its own node tree, not the app\'s\n' +
        '  - does this screen use TestKeys at all? Coverage is uneven: the\n' +
        '    admin screens carry far fewer wrappers than auth/member/rider,\n' +
        '    and several have none\n' +
        '  - did the dump race a transition? waitFor() retries; a bare tree() does not',
    );
  }
  return ids;
}

/** Wait for `selector` to appear, returning its node. */
export async function waitFor(selector, { timeout = 10_000, interval = 500 } = {}) {
  const deadline = Date.now() + timeout;
  let seen = 0;
  do {
    const nodes = await tree();
    seen = nodes.length;
    const hit = nodes.find((n) => matches(n, selector));
    if (hit) return hit;
    await sleep(interval);
  } while (Date.now() < deadline);
  throw new Error(
    `"${selector}" never appeared within ${timeout}ms (last dump had ${seen} nodes). ` +
      'Run identifiers() to see what the tree actually offers.',
  );
}

/** Tap the centre of whatever `selector` resolves to. */
export async function tap(selector, opts) {
  const node = await waitFor(selector, opts);
  if (!node.bounds) throw new Error(`"${selector}" has no bounds to tap.`);
  adb('shell', 'input', 'tap', String(node.bounds.cx), String(node.bounds.cy));
  await sleep(400);
  return node;
}

/** Focus `selector` and type into it. */
export async function type(selector, value, opts) {
  await tap(selector, opts);
  // `input text` takes no spaces; %s is the documented stand-in.
  adb('shell', 'input', 'text', String(value).replace(/ /g, '%s'));
  await sleep(300);
}

/** Clear a focused field by pressing delete, since `input text` only appends. */
export async function clear(selector, { presses = 40 } = {}) {
  await tap(selector);
  adb('shell', 'input', 'keyevent', 'KEYCODE_MOVE_END');
  for (let i = 0; i < presses; i++) adb('shell', 'input', 'keyevent', 'KEYCODE_DEL');
  await sleep(200);
}

export async function assertVisible(selector, opts) {
  await waitFor(selector, opts);
  return true;
}

/** Scroll the screen until `selector` shows up. */
export async function scrollUntil(selector, { maxSwipes = 8, direction = 'up' } = {}) {
  for (let i = 0; i < maxSwipes; i++) {
    const hit = await find(selector);
    if (hit) return hit;
    const { width, height } = await screenSize();
    const x = Math.round(width / 2);
    // Stay well clear of the bezel: a swipe starting within 4pt of an edge is
    // taken as an OS gesture (back / home / shade) instead of a content scroll.
    const [fromY, toY] =
      direction === 'up'
        ? [Math.round(height * 0.75), Math.round(height * 0.35)]
        : [Math.round(height * 0.35), Math.round(height * 0.75)];
    adb('shell', 'input', 'swipe', String(x), String(fromY), String(x), String(toY), '300');
    await sleep(700);
  }
  throw new Error(`"${selector}" not reachable after ${maxSwipes} swipes.`);
}

export async function screenSize() {
  const out = adb('shell', 'wm', 'size');
  const m = out.match(/(\d+)x(\d+)/);
  return { width: Number(m?.[1] ?? 1080), height: Number(m?.[2] ?? 2400) };
}

/** Save a PNG of the current screen. */
export function screenshot(path) {
  writeFileSync(path, adbBuffer('exec-out', 'screencap', '-p'));
  return path;
}

export function launch(pkg = PACKAGE) {
  adb('shell', 'am', 'start', '-n', `${pkg}/.MainActivity`);
}

export function forceStop(pkg = PACKAGE) {
  adb('shell', 'am', 'force-stop', pkg);
}

export function back() {
  adb('shell', 'input', 'keyevent', 'KEYCODE_BACK');
}

export function hideKeyboard() {
  adb('shell', 'input', 'keyevent', 'KEYCODE_ESCAPE');
}
