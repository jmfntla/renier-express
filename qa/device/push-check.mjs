#!/usr/bin/env node
/**
 * RX-O5-TC-05 / TC-06 - does a push notification actually reach a handset?
 *
 *   node qa/device/push-check.mjs                 app backgrounded (default)
 *   node qa/device/push-check.mjs --state killed  app force-stopped
 *   node qa/device/push-check.mjs --state fore    app in the foreground
 *
 * This is the one assertion in the whole objective that cannot be made from a
 * server: FcmService silently no-ops when Firebase credentials are absent, so
 * the API returns 201 and logs "[FCM disabled]" whether or not anything was
 * ever sent. The only witness is the device's own notification shade.
 *
 * Requires: an Android device on `adb devices`, the app installed and logged in
 * as QA_MEMBER_EMAIL, and that member owning an order at `assigned`.
 *
 * Reads qa/.env for QA_BASE_URL and the account credentials.
 */

import { execFileSync } from 'node:child_process';
import { readFileSync } from 'node:fs';
import { dirname, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

const QA_ROOT = resolve(dirname(fileURLToPath(import.meta.url)), '..');
const PACKAGE = 'com.renierexpress.renier_express';

function loadEnv() {
  try {
    for (const line of readFileSync(resolve(QA_ROOT, '.env'), 'utf8').split('\n')) {
      const m = line.match(/^\s*([A-Z0-9_]+)\s*=\s*(.*)\s*$/);
      if (m?.[1] && process.env[m[1]] === undefined) {
        process.env[m[1]] = (m[2] ?? '').replace(/^["']|["']$/g, '');
      }
    }
  } catch {
    /* shell env is fine */
  }
}

const adb = (...args) => execFileSync('adb', args, { encoding: 'utf8', maxBuffer: 64 * 1024 * 1024 });
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));

function option(name, fallback) {
  const i = process.argv.indexOf(`--${name}`);
  return i === -1 ? fallback : process.argv[i + 1];
}

/** Notification records the system currently holds for the app. */
function postedCount() {
  const dump = adb('shell', 'dumpsys', 'notification', '--noredact');
  // Count actual posted records, not incidental package-name mentions in
  // settings blocks and listener allowlists.
  return (dump.match(new RegExp(`NotificationRecord\\([^)]*${PACKAGE}`, 'g')) ?? []).length;
}

function postedTitles() {
  const dump = adb('shell', 'dumpsys', 'notification', '--noredact');
  const titles = [];
  const blocks = dump.split('NotificationRecord(');
  for (const block of blocks) {
    if (!block.includes(PACKAGE)) continue;
    const title = block.match(/android\.title=String \((.*?)\)/)?.[1];
    const text = block.match(/android\.text=String \((.*?)\)/)?.[1];
    if (title || text) titles.push(`${title ?? ''} — ${text ?? ''}`);
  }
  return titles;
}

async function api(path, { method = 'GET', token, body } = {}) {
  const base = process.env.QA_BASE_URL.replace(/\/$/, '');
  const response = await fetch(`${base}${path}`, {
    method,
    headers: {
      Accept: 'application/json',
      ...(body ? { 'Content-Type': 'application/json' } : {}),
      ...(token ? { Authorization: `Bearer ${token}` } : {}),
    },
    body: body ? JSON.stringify(body) : undefined,
  });
  const text = await response.text();
  let parsed = null;
  try {
    parsed = JSON.parse(text);
  } catch {
    parsed = text;
  }
  const data = parsed && typeof parsed === 'object' && 'data' in parsed ? parsed.data : parsed;
  return { ok: response.ok, status: response.status, data, text };
}

async function login(email, password) {
  const r = await api('/auth/login', { method: 'POST', body: { email, password } });
  if (!r.ok) throw new Error(`login failed for ${email}: ${r.status} ${r.text.slice(0, 160)}`);
  return r.data.accessToken;
}

async function main() {
  loadEnv();
  const state = option('state', 'background');

  const devices = adb('devices').trim().split('\n').slice(1).filter((l) => l.includes('\tdevice'));
  if (devices.length === 0) {
    console.error('\n  No Android device on `adb devices`. Plug one in with USB debugging on.\n');
    process.exit(2);
  }
  const model = adb('shell', 'getprop', 'ro.product.model').trim();
  const release = adb('shell', 'getprop', 'ro.build.version.release').trim();

  console.log(`\n  Push delivery check — ${model}, Android ${release}`);
  console.log(`  target ${process.env.QA_BASE_URL}`);
  console.log(`  app state: ${state}\n`);

  const adminToken = await login(process.env.QA_ADMIN_EMAIL, process.env.QA_ADMIN_PASSWORD);
  const memberToken = await login(process.env.QA_MEMBER_EMAIL, process.env.QA_MEMBER_PASSWORD);
  const me = await api('/me', { token: memberToken });
  const myId = me.data?.id;

  const listed = await api('/admin/bookings?limit=200', { token: adminToken });
  const rows = listed.data?.items ?? [];
  const target = rows.find((r) => r.currentStatus === 'assigned' && r.senderId === myId);
  if (!target) {
    console.error(
      `  No order owned by ${process.env.QA_MEMBER_EMAIL} sits at 'assigned'.\n` +
        `  Run: cd qa && npm run seed\n`,
    );
    process.exit(2);
  }

  // Put the app into the requested state.
  if (state === 'killed') {
    adb('shell', 'am', 'force-stop', PACKAGE);
  } else if (state === 'background') {
    adb('shell', 'am', 'start', '-n', `${PACKAGE}/.MainActivity`);
    await sleep(4000);
    adb('shell', 'input', 'keyevent', 'KEYCODE_HOME');
  } else {
    adb('shell', 'am', 'start', '-n', `${PACKAGE}/.MainActivity`);
  }
  await sleep(2000);

  const before = postedCount();
  console.log(`  notifications posted before: ${before}`);

  const firedAt = Date.now();
  const moved = await api(`/orders/${target.id}/status`, {
    method: 'PATCH',
    token: adminToken,
    body: { toStatus: 'out_for_delivery' },
  });
  if (!moved.ok) {
    console.error(`  status change refused: ${moved.status} ${moved.text.slice(0, 200)}`);
    process.exit(2);
  }
  console.log(`  fired: ${target.referenceCode} → out_for_delivery (HTTP ${moved.status})`);

  // Poll the shade rather than sleeping a fixed amount, so a slow push still
  // counts as delivered and the latency figure means something.
  let after = before;
  let waited = 0;
  while (waited < 30_000) {
    await sleep(2000);
    waited = Date.now() - firedAt;
    after = postedCount();
    if (after > before) break;
  }

  // The in-app channel is the control: if this is missing too, the event never
  // fired and the push result says nothing.
  const inApp = await api('/notifications?limit=10', { token: memberToken });
  const inAppRows = inApp.data?.items ?? inApp.data ?? [];
  const inAppHit = inAppRows.some((n) =>
    `${n.title ?? ''} ${n.body ?? ''}`.includes(target.referenceCode),
  );

  console.log();
  console.log(`  in-app notification created : ${inAppHit ? 'YES' : 'NO'}`);
  console.log(`  push arrived on the device  : ${after > before ? `YES after ${Math.round(waited / 1000)}s` : `NO (waited ${Math.round(waited / 1000)}s)`}`);
  if (after > before) {
    for (const title of postedTitles()) console.log(`     ${title}`);
  }

  console.log();
  if (inAppHit && after > before) {
    console.log('  PASS — the event reached the device through the push channel.\n');
    process.exit(0);
  }
  if (!inAppHit) {
    console.log('  INCONCLUSIVE — the in-app notification was not created either, so');
    console.log('  the event itself did not fire. Fix that before reading the push result.\n');
    process.exit(2);
  }
  console.log('  FAIL — the event fired and the in-app notification was created, but no');
  console.log('  push reached the handset.');
  console.log();
  console.log('  Check first: FcmService returns undefined and logs "Firebase Admin');
  console.log('  credentials not configured; FCM disabled." when FIREBASE_PRIVATE_KEY is');
  console.log('  absent or still contains "...". Every send is then a silent no-op and');
  console.log('  the API still answers 2xx. Verify the deployed environment has a real');
  console.log('  service-account key.\n');
  process.exit(1);
}

main().catch((error) => {
  console.error(`\n  push-check failed: ${error.message}\n`);
  process.exit(2);
});
