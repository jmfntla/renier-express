#!/usr/bin/env node
/**
 * What is on the screen right now, as text.
 *
 *   npm run ui                      list selectable ids + labels
 *   npm run ui -- --tap login.submit
 *   npm run ui -- --type login.email you@example.com
 *   npm run ui -- --launch          cold start the app first
 *   npm run ui -- --shot out.png
 *
 * Authoring a flow otherwise means screenshotting, eyeballing the pixel you
 * want and hoping the layout does not move. This prints the ids directly, so a
 * flow step can be written from the output and never mentions a coordinate.
 */

import { deviceInfo, isOffline, loadEnv, requireDevice } from './adb.mjs';
import * as ui from './ui.mjs';

const arg = (name) => {
  const i = process.argv.indexOf(`--${name}`);
  return i === -1 ? null : (process.argv[i + 1] ?? true);
};

function unescape(s) {
  return (s ?? '').replace(/&#10;/g, ' / ').replace(/&amp;/g, '&').trim();
}

async function main() {
  loadEnv();
  requireDevice();
  const { model, release } = deviceInfo();
  console.log(`\n  ${model}, Android ${release}`);
  if (isOffline()) {
    console.log('  WARNING: no default network on the handset. The app will render');
    console.log('  blank and log "Can\'t reach the server" — that is the Wi-Fi, not a bug.');
  }

  if (arg('launch')) {
    ui.forceStop();
    ui.launch();
    await new Promise((r) => setTimeout(r, 7000));
  }

  if (arg('tap')) {
    const id = arg('tap');
    console.log(`  tap ${id}`);
    await ui.tap(id);
    await new Promise((r) => setTimeout(r, 1200));
  }

  if (arg('type')) {
    const id = arg('type');
    const value = process.argv[process.argv.indexOf('--type') + 2];
    console.log(`  type into ${id}`);
    await ui.type(id, value);
    await new Promise((r) => setTimeout(r, 1200));
  }

  const nodes = await ui.tree();
  const selectable = nodes.filter((n) => n.id && !n.id.startsWith('android:'));

  console.log(`\n  ${selectable.length} selectable id(s), ${nodes.length} nodes total\n`);
  for (const n of selectable) {
    const label = unescape(n.desc || n.text);
    console.log(`    ${n.id}${label ? `\n        ${label.slice(0, 110)}` : ''}`);
  }

  const labelled = nodes.filter((n) => !n.id && (n.desc || n.text));
  if (labelled.length) {
    console.log(`\n  ${labelled.length} node(s) with content but NO id — these can only be`);
    console.log('  asserted on by text, or tapped by coordinate until a TestKey is added:\n');
    for (const n of labelled.slice(0, 15)) {
      console.log(`    "${unescape(n.desc || n.text).slice(0, 100)}"`);
    }
  }

  if (arg('shot')) console.log(`\n  saved ${ui.screenshot(arg('shot'))}`);
  console.log();
}

main().catch((error) => {
  console.error(`\n  ${error.message}\n`);
  process.exit(1);
});
