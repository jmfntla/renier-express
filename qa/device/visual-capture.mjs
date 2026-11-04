/**
 * Read-only tour of the admin app on the QA handset, for visual regression.
 *
 *   node device/visual-capture.mjs OUT_DIR [--share]
 *
 * Drives the side-by-side reskin package only, which must already be signed in
 * as an admin. Staging is shared with real data, so this never saves anything:
 * every tap goes through a deny list, dialogs are left with Back or Cancel, and
 * the generate flow is left by force-stop, because backing out of its review
 * step can discard draft batches. --share also opens the Android share sheet
 * from the export dialog and dismisses it without choosing an app.
 *
 * Screenshots hold live names and addresses: keep OUT_DIR out of git.
 */
import { mkdirSync, writeFileSync } from 'node:fs';
import { join } from 'node:path';
import { adb, sleep } from './adb.mjs';
import { back, screenshot, tree, waitFor } from './ui.mjs';

const PKG = 'com.renierexpress.renier_express.reskin';
const ACTIVITY = `${PKG}/com.renierexpress.renier_express.MainActivity`;
const DENY = /save|logout|confirm|delete|remove|generate_invite|approve|reject|copy|assign/i;

const out = process.argv[2];
const share = process.argv.includes('--share');
if (!out) throw new Error('usage: visual-capture.mjs OUT_DIR [--share]');
mkdirSync(out, { recursive: true });
const log = [];

const tapPoint = async (node) => {
  adb('shell', 'input', 'tap', String(node.bounds.cx), String(node.bounds.cy));
  await sleep(500);
};

async function tap(id, opts) {
  if (DENY.test(id)) throw new Error(`refusing to tap "${id}"`);
  await sleep(600);
  await tapPoint(await waitFor(id, { timeout: 8000, ...opts }));
}

async function tapText(label) {
  const nodes = await tree();
  const hit = nodes.find((n) => n.xml?.includes(`content-desc="${label}`) || n.desc?.startsWith(label) || n.text?.startsWith(label));
  if (!hit) throw new Error(`no node labelled "${label}"`);
  if (DENY.test(label)) throw new Error(`refusing to tap "${label}"`);
  await tapPoint(hit);
}

// Ids that prove a shot landed on its screen. A tap can miss during a tab
// transition, and a wrong screen must fail rather than be diffed as if right.
const PROOF = {
  '01_home': 'admin.home.stat.deliveries',
  '02_manage_bookings': 'admin.manage.tab.orders',
  '03_manage_batches': 'admin.manage.date_filter.batches',
  '09_settings': 'admin.profile.cutoff_time',
  '10_cutoff_dialog': 'admin.profile.cutoff_cancel',
  '12_capacity_dialog': 'admin.profile.capacity_cancel',
  '13_fee_dialog': 'admin.profile.fee_cancel',
  '16_analytics': 'admin.analytics.date_range',
  '22_generate_date_step': 'admin.flow.continue',
};

async function shot(name) {
  await sleep(2500);
  screenshot(join(out, `${name}.png`));
  const ids = (await tree()).map((n) => n.id).filter(Boolean).sort();
  writeFileSync(join(out, `${name}.ids.txt`), ids.join('\n'));
  const proof = PROOF[name];
  if (proof && !ids.some((id) => id.endsWith(proof))) {
    throw new Error(`${name} is on the wrong screen: no ${proof}`);
  }
  if (name === '08_alerts' && ids.some((id) => id.endsWith('admin.home.stat.deliveries'))) {
    throw new Error('08_alerts is on the wrong screen: Home');
  }
  log.push(`ok   ${name}`);
}

async function step(name, fn) {
  try {
    await fn();
  } catch (error) {
    log.push(`FAIL ${name}: ${error.message.split('\n')[0]}`);
  }
}

const swipeUp = async () => {
  adb('shell', 'input', 'swipe', '540', '1800', '540', '700', '400');
  await sleep(900);
};

function start() {
  adb('shell', 'am', 'force-stop', PKG);
  adb('shell', 'am', 'start', '-W', '-n', ACTIVITY);
}

start();
await sleep(5000);

await step('home', async () => {
  await tap('nav.home');
  await waitFor('admin.home.stat.deliveries', { timeout: 15000 });
  await shot('01_home');
});
await step('bookings', async () => {
  await tap('nav.manage');
  await tap('admin.manage.tab.orders');
  await shot('02_manage_bookings');
});
await step('batches', async () => {
  await tap('admin.manage.tab.batches');
  await shot('03_manage_batches');
  // The filter defaults to today, which is often empty on staging.
  await tap('admin.manage.date_clear');
  await shot('03b_manage_batches_all');
  const nodes = await tree();
  const card = nodes.find((n) => /batch.*card|card.*batch/i.test(n.id ?? ''));
  if (!card) throw new Error('no batch card on screen');
  await tapPoint(card);
  await shot('04_batch_detail');
  await swipeUp();
  await shot('05_batch_detail_stops');
  back();
  await sleep(800);
});
await step('members', async () => {
  await tap('admin.manage.tab.members');
  await shot('06_manage_members');
});
await step('riders', async () => {
  await tap('admin.manage.tab.riders');
  await shot('07_manage_riders');
});
await step('alerts', async () => {
  await tap('nav.alerts');
  await shot('08_alerts');
});
await step('settings', async () => {
  await tap('nav.settings');
  await shot('09_settings');
});
await step('cutoff', async () => {
  await tap('admin.profile.cutoff_time');
  await shot('10_cutoff_dialog');
  await tap('admin.profile.cutoff_field');
  await shot('11_cutoff_picker');
  back();
  await sleep(700);
  await tap('admin.profile.cutoff_cancel', { timeout: 3000 }).catch(() => back());
  await sleep(700);
});
await step('capacity', async () => {
  await tap('admin.profile.capacity');
  await shot('12_capacity_dialog');
  await tap('admin.profile.capacity_cancel');
});
await step('fee', async () => {
  await tap('admin.profile.delivery_fee');
  await shot('13_fee_dialog');
  await tap('admin.profile.fee_cancel');
});
await step('export', async () => {
  await swipeUp();
  await tap('admin.profile.export');
  await sleep(2500);
  await shot('14_settings_export');
  if (share) {
    await tapText('Share file');
    await sleep(2000);
    screenshot(join(out, '15_share_sheet.png'));
    log.push('ok   15_share_sheet');
    back();
    await sleep(1000);
  }
  back();
  await sleep(800);
});
await step('analytics', async () => {
  start();
  await sleep(5000);
  await tap('nav.settings');
  await tap('admin.profile.analytics');
  await shot('16_analytics');
  await swipeUp();
  await shot('17_analytics_lower');
  back();
  await sleep(800);
});
await step('predictions', async () => {
  await tap('nav.home');
  await tap('admin.home.ai_insights');
  await shot('18_predictions');
  await swipeUp();
  await shot('19_predictions_lower');
  back();
  await sleep(800);
});
await step('invite codes', async () => {
  await swipeUp();
  await tap('admin.home.invite_codes');
  await shot('20_invite_codes');
  back();
  await sleep(800);
});
await step('create booking', async () => {
  await swipeUp();
  await tap('admin.home.new_manual_delivery');
  await shot('21_create_booking');
  back();
  await sleep(800);
});
await step('generate', async () => {
  await tapText('Create batches').catch(() => tapText('Generate Batches Now'));
  await shot('22_generate_date_step');
  await swipeUp();
  await shot('23_generate_date_step_lower');
});
adb('shell', 'am', 'force-stop', PKG);

writeFileSync(join(out, 'capture.log'), `${log.join('\n')}\n`);
console.log(log.join('\n'));
