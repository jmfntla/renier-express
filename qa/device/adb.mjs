/**
 * The one place that finds and runs adb.
 *
 * Every other device script imports this instead of shelling out to a bare
 * `adb`, which is not on PATH on every machine: the macOS homebrew
 * `android-commandlinetools` cask symlinks sdkmanager and avdmanager into
 * /opt/homebrew/bin but leaves platform-tools where it unpacked them, so
 * `which adb` finds nothing while `flutter doctor` reports the toolchain OK.
 */

import { execFileSync } from 'node:child_process';
import { existsSync, readFileSync } from 'node:fs';
import { homedir } from 'node:os';
import { dirname, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

export const QA_ROOT = resolve(dirname(fileURLToPath(import.meta.url)), '..');
export const PACKAGE = 'com.renierexpress.renier_express';

export const sleep = (ms) => new Promise((r) => setTimeout(r, ms));

/** Candidate adb locations, best first. */
function candidates() {
  const sdks = [process.env.ANDROID_HOME, process.env.ANDROID_SDK_ROOT].filter(Boolean);
  return [
    process.env.ADB,
    ...sdks.map((sdk) => resolve(sdk, 'platform-tools/adb')),
    ...sdks.map((sdk) => resolve(sdk, 'platform-tools/adb.exe')),
    resolve(homedir(), 'Library/Android/sdk/platform-tools/adb'),
    '/opt/homebrew/share/android-commandlinetools/platform-tools/adb',
    '/usr/local/share/android-commandlinetools/platform-tools/adb',
    resolve(homedir(), 'Android/Sdk/platform-tools/adb'),
  ].filter(Boolean);
}

function onPath() {
  try {
    execFileSync('adb', ['version'], { stdio: 'ignore' });
    return 'adb';
  } catch {
    return null;
  }
}

let cachedAdb = null;

/** Absolute path to a working adb, or an error naming everything that was tried. */
export function adbPath() {
  if (cachedAdb) return cachedAdb;
  const tried = candidates();
  cachedAdb = tried.find((p) => existsSync(p)) ?? onPath();
  if (!cachedAdb) {
    throw new Error(
      'adb not found. Tried, in order:\n' +
        tried.map((p) => `  ${p}`).join('\n') +
        '\n  adb (on PATH)\n\n' +
        'Set ADB=/path/to/adb, or export ANDROID_HOME. On macOS with the\n' +
        'android-commandlinetools cask this is usually:\n' +
        '  export ADB=/opt/homebrew/share/android-commandlinetools/platform-tools/adb',
    );
  }
  return cachedAdb;
}

/** Serial this process talks to, when more than one device is attached. */
function serialArgs() {
  const serial = process.env.ANDROID_SERIAL;
  return serial ? ['-s', serial] : [];
}

/** Run adb and return stdout. Throws on a non-zero exit. */
export function adb(...args) {
  return execFileSync(adbPath(), [...serialArgs(), ...args], {
    encoding: 'utf8',
    maxBuffer: 64 * 1024 * 1024,
  });
}

/** Run adb and return raw stdout bytes. Required for `exec-out screencap`,
 * whose PNG is corrupted by any string decoding. */
export function adbBuffer(...args) {
  return execFileSync(adbPath(), [...serialArgs(), ...args], {
    encoding: 'buffer',
    maxBuffer: 64 * 1024 * 1024,
  });
}

/** Run adb and return stdout, or null if it failed. For probes. */
export function adbOrNull(...args) {
  try {
    return adb(...args);
  } catch {
    return null;
  }
}

/**
 * Assert exactly one usable device and return its serial.
 *
 * Distinguishes `unauthorized` from absent, because the remedy is completely
 * different and the raw adb error ("$ADB_VENDOR_KEYS is not set") sends people
 * looking in the wrong place. An unauthorized device fails EVERY command,
 * `adb shell` and `get-state` included, so there is nothing to fall back to.
 */
export function requireDevice() {
  const rows = execFileSync(adbPath(), ['devices'], { encoding: 'utf8' })
    .trim()
    .split('\n')
    .slice(1)
    .map((line) => line.trim())
    .filter(Boolean)
    .map((line) => {
      const [serial, state] = line.split(/\s+/);
      return { serial, state };
    });

  const unauthorized = rows.filter((r) => r.state === 'unauthorized');
  const ready = rows.filter((r) => r.state === 'device');

  if (ready.length === 0 && unauthorized.length > 0) {
    throw new Error(
      `Device ${unauthorized[0].serial} is attached but unauthorized.\n\n` +
        'Unlock the handset and tap "Allow USB debugging" on the RSA fingerprint\n' +
        'prompt, ticking "Always allow from this computer". If no prompt appears:\n' +
        '  - set the USB mode to File Transfer (MTP), not charging-only\n' +
        '  - Developer options > Revoke USB debugging authorizations, then replug\n',
    );
  }
  if (ready.length === 0) {
    throw new Error('No Android device on `adb devices`. Plug one in with USB debugging on.');
  }
  if (ready.length > 1 && !process.env.ANDROID_SERIAL) {
    throw new Error(
      `${ready.length} devices attached. Pick one with ANDROID_SERIAL=<serial>:\n` +
        ready.map((r) => `  ${r.serial}`).join('\n'),
    );
  }
  return process.env.ANDROID_SERIAL ?? ready[0].serial;
}

/** Model and Android release, for run headers. */
export function deviceInfo() {
  return {
    model: adb('shell', 'getprop', 'ro.product.model').trim(),
    release: adb('shell', 'getprop', 'ro.build.version.release').trim(),
    sdk: adb('shell', 'getprop', 'ro.build.version.sdk').trim(),
  };
}

/**
 * True when the handset has no default network.
 *
 * Worth checking before blaming the app for an empty screen: with Wi-Fi
 * disconnected the app renders blank and logs "Failed to refresh notification
 * badge: Can't reach the server", which reads like a crash and is not one.
 */
export function isOffline() {
  const out = adbOrNull('shell', 'dumpsys', 'connectivity');
  if (!out) return false;
  return /Active default network:\s*none/i.test(out);
}

/** Whether the app under test is installed. */
export function isInstalled(pkg = PACKAGE) {
  return (adbOrNull('shell', 'pm', 'list', 'packages', pkg) ?? '').includes(`package:${pkg}`);
}

/** Load qa/.env into process.env without clobbering anything already set. */
export function loadEnv(root = QA_ROOT) {
  try {
    for (const line of readFileSync(resolve(root, '.env'), 'utf8').split('\n')) {
      const m = line.match(/^\s*([A-Z0-9_]+)\s*=\s*(.*)\s*$/);
      if (m?.[1] && process.env[m[1]] === undefined) {
        process.env[m[1]] = (m[2] ?? '').replace(/^["']|["']$/g, '');
      }
    }
  } catch {
    /* shell env is fine */
  }
}
